# This function also runs in the downloaded script, on the retained ratings.
viewer_identification <- function(ratings, person, facets, rank) {
  cols <- c(person, intersect(facets, rank$facets))
  finding <- function(label, terms, evidence, action) {
    data.frame(Findings = label, Effects = paste(terms, collapse = " + "),
               Evidence = evidence, Action = action)
  }
  if (is.na(rank$full_rank)) {
    return(finding("Location rank not assessed", cols, rank$reason,
                   "Review the model and assignment design before interpreting separate effects."))
  }
  if (length(rank$anchored_facets) || rank$fixed_persons > 0L) {
    return(finding("Conditional location rank", cols,
                   sprintf("Rank %d of %d with anchors.", rank$rank, rank$columns),
                   "Review the anchor constraints and check the intended contrast after fitting."))
  }

  # Count groups for just this pair. A third column can connect the full graph.
  groups <- function(a, b) {
    b <- b + max(a)
    parent <- seq_len(max(b))
    while (length(a)) {
      lo <- pmin(a, b)
      # Use the smallest neighbour even if a level occurs on many edges.
      o <- order(lo, decreasing = TRUE, method = "radix")
      parent[pmax(a, b)[o]] <- lo[o]
      while (any(parent != parent[parent])) parent <- parent[parent]
      a <- parent[a]
      b <- parent[b]
      keep <- a != b
      a <- a[keep]
      b <- b[keep]
    }
    sum(parent == seq_along(parent))
  }
  ids <- unname(lapply(ratings[cols], function(x) match(x, unique(x))))
  n <- vapply(ids, max, integer(1L))
  active <- which(n > 1L)
  rows <- links <- list()
  results <- function() unique(do.call(rbind, c(rows, links)))
  if (rank$full_rank) {
    rows[[1L]] <- finding("Full location rank", cols,
                          sprintf("Rank %d of %d on the retained rows.", rank$rank, rank$columns),
                          "Check shared responses and score patterns before interpreting a contrast.")
  }
  # For each new block, its largest deficit with an earlier block contributes
  # at least that many independent dependencies to the full design.
  explained <- integer(length(cols))
  for (j in active) for (i in active[active < j]) {
    pair <- cols[c(i, j)]
    keep <- !duplicated(data.frame(a = ids[[i]], b = ids[[j]]))
    a <- ids[[i]][keep]
    b <- ids[[j]][keep]
    nested <- length(a) == n[c(i, j)]
    k <- if (rank$full_rank) 1L else if (any(nested)) min(n[i], n[j]) else groups(a, b)
    if (k == 1L) {
      shared <- c(sum(tabulate(a) > 1L), sum(tabulate(b) > 1L))
      for (s in which(shared == 1L)) {
        links[[length(links) + 1L]] <- finding(
          "Single shared level", pair,
          sprintf("Only one %s level links different %s levels. This pair is connected.",
                  pair[s], pair[3L - s]),
          "Check sensitivity to this link and seek more shared levels.")
      }
      next
    }
    explained[j] <- max(explained[j], k - 1L)
    rows[[length(rows) + 1L]] <- if (all(nested)) {
      finding("One-to-one confounding", pair,
              sprintf("Each %s level matches one %s level and vice versa (%d pairs).",
                      pair[1L], pair[2L], k),
              "Use one effect if both columns label the same grouping. Otherwise seek crossed assignments.")
    } else if (any(nested)) {
      inner <- pair[nested]
      outer <- pair[!nested]
      finding("Nested levels", pair,
              sprintf("Each of the %d %s levels occurs at only one of the %d %s levels.",
                      length(a), inner, k, outer),
              if (inner == person)
                sprintf("Separating %s from %s requires variation within %s or additional assumptions.",
                        outer, inner, inner)
              else if (outer == person)
                sprintf("If %s just labels responses, use it as the response ID only.", inner)
              else
                sprintf("Review the role of %s or seek assignments that vary %s within %s.", inner, outer, inner))
    } else {
      finding("Disconnected groups", pair,
              sprintf("These two columns form %d groups. Between-group effects cannot be separated.", k),
              "Arrange shared assignments across groups before comparing them.")
    }
  }
  if (sum(explained) == rank$deficit) return(results())

  # As in the location rank check, absorb the largest set of indicators.
  # Keep the reference rows to recover its role in each dependence.
  pivot <- which.max(n)
  other <- setdiff(active, pivot)
  width <- n[other] - 1L
  idx <- do.call(cbind, ids[other]) - 1L
  idx <- sweep(idx, 2L, cumsum(width) - width, "+") * (idx > 0L)
  first <- match(ids[[pivot]], ids[[pivot]])
  ref <- idx[unique(first), , drop = FALSE]
  base <- idx[first, , drop = FALSE]
  same <- idx == base
  idx[same] <- base[same] <- 0L
  delta <- unique(cbind(idx, base)[rowSums(!same) > 0L, , drop = FALSE])
  nz <- which(delta > 0L, arr.ind = TRUE)
  used <- sort(unique(delta[nz]))
  if (!length(used)) return(results())
  unresolved <- function(reason) {
    rbind(finding("Further dependencies unresolved", cols[active], reason,
                  "Review the joint assignments. Some location effects cannot be separated."), results())
  }
  if (as.double(nrow(delta)) * length(used) > 8e6)
    return(unresolved("The reduced design exceeds the dense QR size limit."))
  x <- matrix(0, nrow(delta), length(used))
  x[cbind(nz[, 1L], match(delta[nz], used))] <- ifelse(nz[, 2L] <= length(other), 1, -1)
  q <- qr(x, tol = 1e-10)
  if (q$rank + n[pivot] != rank$rank)
    return(unresolved("The numerical rank differs between parameterizations."))
  if (q$rank == ncol(x)) return(results())
  basis <- seq_len(q$rank)
  dependent <- seq.int(q$rank + 1L, ncol(x))
  weights <- backsolve(q$qr[basis, basis, drop = FALSE], q$qr[basis, dependent, drop = FALSE])
  block <- rep(other, width)
  index <- used[q$pivot]
  for (j in seq_along(dependent)) {
    beta <- numeric(sum(width))
    beta[index[basis]] <- -weights[, j]
    beta[index[dependent[j]]] <- 1
    terms <- unique(block[abs(beta) > 1e-10])
    if (length(terms) < 2L) next
    # Only a shift varying across reference rows requires a pivot effect.
    shift <- rowSums(matrix(c(0, beta)[ref + 1L], nrow = nrow(ref)))
    if (any(abs(shift) > 1e-10)) terms <- sort(c(pivot, terms))
    if (length(terms) < 3L) next
    rows[[length(rows) + 1L]] <- finding(
      "Joint linear dependence", cols[terms],
      "A combination of these effects leaves every observed location unchanged.",
      "Check missing combinations and collect assignments that vary these effects independently.")
  }
  results()
}
