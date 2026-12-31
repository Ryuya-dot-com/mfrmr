# Retain only the columns needed to project observed assignments. The score
# and other columns of the source table are never part of graph$data.
.mfrm_assignment_graph <- function(enc, rater, response_id) {
  d <- enc$retained_data
  if (!is.null(response_id)) {
    if (!is.character(response_id) || length(response_id) != 1L || is.na(response_id) ||
        !nzchar(response_id) || !response_id %in% names(d) ||
        response_id %in% c(rater, enc$score_col) ||
        !is.atomic(d[[response_id]]) || !is.null(dim(d[[response_id]])))
      stop("response_id must name one ID column distinct from the rater and score.", call. = FALSE)
  }
  cols <- unique(c(enc$person_col, enc$base_facets, response_id))
  ids <- as.data.frame(d[cols], stringsAsFactors = FALSE, optional = TRUE)
  ids[] <- lapply(ids, function(x) {
    value <- trimws(.mfrm_id_labels(x, "assignment graph (person, facet or response_id)"))
    value[is.na(x) | !nzchar(value)] <- NA_character_
    value
  })
  ids <- unique(ids)
  rownames(ids) <- NULL
  list(person = enc$person_col, facets = enc$base_facets, rater = rater,
       response_id = response_id, data = ids)
}

.mfrm_response_labels <- function(g) {
  if (is.null(g$response_id))
    stop("Supply response_id to check_mfrm_connectivity() for response-level results.", call. = FALSE)
  person <- g$data[[g$person]]
  response <- g$data[[g$response_id]]
  if (g$person == g$response_id) return(person)
  if (anyNA(response))
    stop("A retained rating has a missing response ID. Complete the IDs or use unit = 'person'.",
         call. = FALSE)
  # Label unique tuples once. A separator inside an ID must never merge nodes.
  key <- paste(match(person, unique(person)), match(response, unique(response)))
  first <- !duplicated(key)
  labels <- paste(person[first], response[first], sep = " / ")
  if (anyDuplicated(labels))
    labels <- paste(encodeString(person[first], quote = '"'), encodeString(response[first], quote = '"'), sep = " / ")
  labels[match(key, key[first])]
}

# Component membership belongs to the selected two sets of nodes, independent
# of the model's all-facet subsets and of the person-based spectral diagnostics.
.mfrm_graph_view <- function(x, unit, facets = NULL, raters = NULL, bridges = TRUE) {
  g <- x$graph
  if (is.null(g))
    stop("Use keep_graph = TRUE in check_mfrm_connectivity() to retain assignments.", call. = FALSE)
  by_rater <- is.null(facets)
  if (by_rater) {
    if (is.null(g$rater))
      stop("Specify rater_facet in check_mfrm_connectivity() or use type = 'facets'.", call. = FALSE)
    facets <- c(g$person, g$rater)
  } else if (!is.character(facets) || length(facets) != 2L || anyDuplicated(facets) ||
             !all(facets %in% c(g$person, g$facets))) {
    stop("facets must name two distinct person or model facet columns.", call. = FALSE)
  }
  d <- g$data
  sides <- facets
  if (unit == "response") {
    if (!g$person %in% facets)
      stop("A response view must include the person column.", call. = FALSE)
    d[[g$person]] <- .mfrm_response_labels(g)
    sides[facets == g$person] <- paste(unique(c(g$person, g$response_id)), collapse = " / ")
  }
  edges <- unique(data.frame(Person = d[[facets[1L]]], Rater = d[[facets[2L]]]))
  if (!is.null(raters)) {
    if (!(is.character(raters) || is.factor(raters) || is.numeric(raters)) ||
        !is.null(dim(raters)) || !length(raters) || anyNA(raters) ||
        !all(as.character(raters) %in% edges$Rater))
      stop("raters must select observed rater IDs.", call. = FALSE)
    edges <- edges[edges$Rater %in% as.character(raters), , drop = FALSE]
  }
  audit <- mfrm_bipartite_components(edges, "Rater", "observed", include_membership = TRUE)
  ids <- character()
  if (by_rater && bridges) {
    ids <- if (unit == "person" && is.null(raters)) x$rater_linkage$bridge_persons else
      .mfrm_linkage_bridges(edges, audit$summary$Components, unique(edges$Rater))
  }
  edges$Component <- unname(audit$membership[edges$Rater])
  list(edges = edges, sides = sides, components = audit$components, bridges = ids)
}

# Edges have already been deduplicated at the selected unit. A set of
# common units can carry every link between panels even without a cut vertex.
.mfrm_without_common <- function(edges) {
  raters <- .mfrm_sort_radix(unique(edges$Rater))
  if (length(raters) < 2L) return(NULL)
  units <- unique(edges$Person)
  id <- match(edges$Person, units)
  common <- tabulate(id) == length(raters)
  if (!any(common)) return(NULL)
  membership <- stats::setNames(rep(NA_integer_, length(raters)), raters)
  if (!all(common)) {
    rest <- edges[!common[id], , drop = FALSE]
    audit <- mfrm_bipartite_components(rest, "Rater", "observed", include_membership = TRUE)
    # Number groups by the first rater in each so row order is immaterial.
    membership[names(audit$membership)] <- audit$membership
    groups <- unique(membership[!is.na(membership)])
    membership[] <- match(membership, groups)
  }
  list(n_common = sum(common), n_remaining = sum(!common),
       n_components = length(unique(membership[!is.na(membership)])),
       membership = membership)
}

.mfrm_common_note <- function(x, unit = "person") {
  if (is.null(x) || !x$n_remaining) return(character())
  lost <- sum(is.na(x$membership))
  if (x$n_components == 1L && !lost) return(character())
  sprintf("Removing all %d common %s leaves %d rater group(s) and %d rater(s) without ratings.",
          x$n_common, if (unit == "person") "person ID(s)" else "response ID(s)",
          x$n_components, lost)
}

# Return only positive overlaps. Isolated raters are kept in the node table.
.mfrm_graph_pairs <- function(edges) {
  raters <- .mfrm_sort_radix(unique(edges$Rater))
  incidence <- Matrix::sparseMatrix(i = match(edges$Person, unique(edges$Person)),
                                    j = match(edges$Rater, raters), x = 1)
  pairs <- Matrix::summary(Matrix::triu(Matrix::crossprod(incidence), k = 1L))
  data.frame(RaterA = raters[pairs$i], RaterB = raters[pairs$j], Shared = as.integer(pairs$x))
}

.mfrm_print_score_profile_note <- function(profile) {
  if (any(profile$SingleCells > 0 & profile$SharedCells > 0)) {
    cat("Inspect score_profile and check how responses were selected for double scoring.\n")
    cat("Assignment by examinee ability can bias severity comparisons even in a connected design.\n")
  }
}

print.mfrm_connectivity <- function(x, ...) {
  if (!is.null(x$double_scoring)) {
    .mfrm_print_double_scoring(x$double_scoring)
    .mfrm_print_score_profile_note(x$score_profile)
    if (is.null(x$n_obs)) return(invisible(x))
  }
  if (!is.null(x$selection)) .mfrm_print_selection(x$selection)
  cat(sprintf("Ratings: %d | Persons: %d | All-facet subsets: %d\n", x$n_obs, x$n_person, x$n_subsets))
  .mfrm_print_design(x)
  if (!is.null(x$rater_linkage))
    cat(sprintf("Person-rater components: %d\n", x$rater_linkage$n_components))
  note <- .mfrm_common_note(x$rater_linkage$without_common)
  if (length(note)) cat(strwrap(note), sep = "\n")
  if (isTRUE(x$informative_connectivity$extreme_only_bridge)) {
    ic <- x$informative_connectivity
    parts <- character()
    if (isTRUE(ic$n_persons_extreme_excluded > 0L)) {
      parts <- c(parts, sprintf("%d extreme persons", ic$n_persons_extreme_excluded))
    }
    if (length(ic$extreme_facet_levels)) {
      parts <- c(parts, sprintf("extreme facet level(s): %s", paste(ic$extreme_facet_levels, collapse = ", ")))
    }
    cat(sprintf("Informative graph: %d subset(s), rank %d of %d (%s excluded; extreme-only bridge)\n",
                ic$n_subsets, ic$rank, ic$columns, paste(parts, collapse = "; ")))
  }
  id <- x$graph$response_id
  if (!is.null(id)) {
    cat("Response ID within person:", id, "\n")
    if (identical(id, x$graph$person))
      cat("Using the person ID assumes one performance per person. Use a separate ID for different versions.\n")
    if (is.null(x$graph$rater)) {
      cat("Specify rater_facet to check which raters share responses.\n")
    } else if (anyNA(x$graph$data[[id]])) {
      cat("Response-rater components unavailable. Complete missing response IDs.\n")
    } else {
      groups <- nrow(.mfrm_graph_view(x, "response", bridges = FALSE)$components)
      cat(sprintf("Response-rater components: %d\n", groups))
      if (groups > 1L)
        cat('No shared responses link these groups. Inspect summary(x, unit = "response").\n')
    }
  }
  invisible(x)
}

.mfrm_print_design <- function(x) {
  d <- x$design_rank
  if (is.null(d)) return(invisible(NULL))
  if (!is.na(d$full_rank))
    cat(sprintf("Person and facet design rank: %d of %d (deficit %d)\n",
                d$rank, d$columns, d$deficit))
  message <- x$diagnosis %||% .mfrm_design_diagnosis(x)
  cat(strwrap(message, width = getOption("width")), sep = "\n")
  invisible(NULL)
}

summary.mfrm_connectivity <- function(object, unit = c("person", "response"), ...) {
  unit <- match.arg(unit)
  if (is.null(object$n_obs) && !is.null(object$double_scoring))
    return(object$double_scoring$overview)
  out <- list(model = data.frame(Ratings = object$n_obs, Persons = object$n_person,
                                 AllFacetSubsets = object$n_subsets))
  if (!is.null(object$double_scoring)) out$double_scoring <- object$double_scoring$overview
  if (!is.null(object$selection)) {
    out$selection <- object$selection
    out$selection$records <- NULL
    class(out) <- c("summary.mfrm_connectivity", "list")
  }
  if (!is.null(object$score_profile)) out$score_profile <- object$score_profile
  if (!is.null(object$design_rank)) {
    out$design_rank <- object$design_rank
    out$diagnosis <- object$diagnosis %||% .mfrm_design_diagnosis(object)
    out$rater_links <- object$rater_links
    out$rater_groups <- object$rater_groups
    class(out) <- c("summary.mfrm_connectivity", "list")
  }
  if (is.null(object$graph$rater) && unit == "person") return(out)
  view <- .mfrm_graph_view(object, unit)
  comp <- view$components
  out$components <- data.frame(Unit = unit, Component = comp$Component, Units = comp$Persons,
                               Raters = comp$FacetLevels, Assignments = comp$Edges,
                               RaterIDs = comp$LevelLabels)
  out$bridges <- if (nrow(comp) == 1L) view$bridges else NA_character_
  out$shared <- .mfrm_graph_pairs(view$edges)
  out$pair_counts <- data.frame(Unit = unit, Direct = nrow(out$shared),
                                Possible = choose(sum(comp$FacetLevels), 2L))
  out$without_common <- .mfrm_without_common(view$edges)
  out
}

print.summary.mfrm_connectivity <- function(x, ...) {
  print(x$model, row.names = FALSE)
  if (!is.null(x$double_scoring)) print(x$double_scoring, row.names = FALSE)
  .mfrm_print_score_profile_note(x$score_profile)
  if (!is.null(x$selection)) .mfrm_print_selection(x$selection)
  .mfrm_print_design(x)
  if (!is.null(x$rater_links) && nrow(x$rater_links) > 1L) {
    cat("\nObserved rater groups by shared levels\n")
    print(x$rater_links, row.names = FALSE)
  }
  if (!is.null(x$components)) {
    cat("\nRater groups in this view\n")
    print(x$components, row.names = FALSE)
    if (length(x$bridges) && !anyNA(x$bridges))
      cat("Bridge IDs:", paste(x$bridges, collapse = ", "), "\n")
    if (!is.null(x$pair_counts)) {
      cat(sprintf("Pairs sharing at least one %s: %.0f of %.0f\n",
                  x$pair_counts$Unit, x$pair_counts$Direct, x$pair_counts$Possible))
      note <- .mfrm_common_note(x$without_common, x$pair_counts$Unit)
      if (length(note)) cat(strwrap(note), sep = "\n")
    }
    if (nrow(x$shared)) {
      cat("\nRater pairs with shared units\n")
      print(x$shared, row.names = FALSE)
    } else cat("No rater pair shares a unit.\n")
  }
  invisible(x)
}
