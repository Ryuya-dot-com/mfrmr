.mfrm_network_robustness <- function(edges, audit, panels) {
  persons <- unique(edges$Person)
  raters <- unique(edges$Rater)
  n <- length(persons) + length(raters)
  i <- match(edges$Person, persons)
  j <- length(persons) + match(edges$Rater, raters)
  degree <- tabulate(c(i, j), n)
  L <- Matrix::Diagonal(n, degree) -
    Matrix::sparseMatrix(i = i, j = j, x = rep(1, length(i)), dims = c(n, n), symmetric = TRUE)
  components <- audit$summary$Components
  lambda <- if (components > 1L) {
    0
  } else if (n <= 128L) {
    sort(eigen(as.matrix(L), symmetric = TRUE, only.values = TRUE)$values)[2L]
  } else if (requireNamespace("RSpectra", quietly = TRUE)) {
    tryCatch({
      # RSpectra dispatches on general compressed sparse matrices.
      sparse <- methods::as(L, "generalMatrix")
      values <- RSpectra::eigs_sym(sparse, k = 2L, which = "SA", opts = list(retvec = FALSE))$values
      if (length(values) == 2L) max(values) else NA_real_
    }, error = function(e) NA_real_)
  } else {
    NA_real_
  }

  status <- if (components > 1L) "disconnected" else if (is.finite(lambda)) "available" else "sparse_eigenvalue_unavailable"
  overview <- data.frame(Persons = length(persons), Raters = length(raters),
                         Edges = nrow(edges), Components = components,
                         FiedlerValue = if (is.finite(lambda)) max(lambda, 0) else NA_real_,
                         EdgeWeight = "one per observed person-rater pair", Status = status)
  resistance <- NULL
  if (!is.null(panels)) {
    if (!is.character(panels) || is.null(names(panels)) || anyNA(panels) ||
        any(!nzchar(panels)) || anyNA(names(panels)) || anyDuplicated(names(panels)) ||
        length(unique(panels)) < 2L || any(!names(panels) %in% raters)) {
      stop("rater_panels must map unique observed rater IDs to at least two panel labels.", call. = FALSE)
    }
    members <- split(names(panels), panels)
    pair <- utils::combn(names(members), 2L)
    rcomp <- audit$membership[raters]
    pcomp <- rcomp[match(edges$Rater[match(persons, edges$Person)], raters)]
    component <- c(pcomp, rcomp)
    keep <- which(!duplicated(component))
    free <- setdiff(seq_len(n), keep)
    factor <- Matrix::Cholesky(Matrix::forceSymmetric(L[free, free]), LDL = FALSE)
    resistance <- do.call(rbind, lapply(seq_len(ncol(pair)), function(k) {
      a <- members[[pair[1L, k]]]
      b <- members[[pair[2L, k]]]
      contrast <- numeric(n)
      contrast[length(persons) + match(a, raters)] <- 1 / length(a)
      contrast[length(persons) + match(b, raters)] <- -1 / length(b)
      balanced <- all(abs(rowsum(contrast, component)) < 1e-12)
      value <- if (balanced)
        max(0, sum(contrast[free] * Matrix::solve(factor, contrast[free]))) else Inf
      data.frame(PanelA = pair[1L, k], PanelB = pair[2L, k], RatersA = length(a),
                 RatersB = length(b), EffectiveResistance = value,
                 Status = if (balanced) "available" else "disconnected_contrast")
    }))
  }
  list(overview = overview, panel_resistance = resistance)
}

# Each edge is one observed assignment across the supplied rows, regardless of
# the number of criteria. Never infer shared identities from similar labels.
.mfrm_peer_assignments <- function(edges, peer_ids, peer_groups, external = NULL) {
  mapping <- function(x, needed, arg) {
    if (is.null(names(x)) || !is.null(dim(x)) ||
        !(is.character(x) || is.factor(x) || is.numeric(x)) || anyNA(x) ||
        (is.numeric(x) && any(!is.finite(x))))
      stop(arg, " must be a named vector of identifiers.", call. = FALSE)
    keys <- trimws(names(x))
    values <- trimws(as.character(x))
    if (anyNA(keys) || anyDuplicated(keys) || any(!nzchar(keys)) || any(!nzchar(values)))
      stop(arg, " needs unique names and nonblank IDs.", call. = FALSE)
    missing <- setdiff(needed, keys)
    if (length(missing))
      stop(arg, " has no entry for: ", paste(utils::head(missing, 5L), collapse = ", "), call. = FALSE)
    stats::setNames(values, keys)
  }
  if (isTRUE(peer_ids)) {
    who <- edges$Rater
  } else {
    ids <- mapping(peer_ids, edges$Rater, "peer_ids")
    if (anyDuplicated(unname(ids)))
      stop("peer_ids must map raters to distinct person IDs.", call. = FALSE)
    who <- unname(ids[edges$Rater])
  }
  edges$RaterPerson <- who
  # Keep judges who only assessed reference work in the participant roster.
  judges <- unique(who)
  if (length(external)) {
    if (any(judges %in% names(external)))
      stop("An external script in peer_benchmarks cannot also be a participant who rates.", call. = FALSE)
    selected <- edges$Person %in% names(external)
    benchmarks <- edges[selected, , drop = FALSE]
    benchmarks$Anchor <- unname(external[benchmarks$Person])
    edges <- edges[!selected, , drop = FALSE]
    who <- edges$RaterPerson
  }
  edges$Self <- who == edges$Person
  # Integer indices avoid collisions when the original labels contain separators.
  people <- union(judges, edges$Person)
  i <- match(who, people)
  j <- match(edges$Person, people)
  edges$Reciprocal <- !edges$Self & paste(j, i) %in% paste(i, j)
  tab <- data.frame(Assignments = nrow(edges), Self = sum(edges$Self),
                    PeerAssignments = sum(!edges$Self),
                    MutualPairs = sum(edges$Reciprocal) %/% 2L,
                    OneWay = sum(!edges$Self & !edges$Reciprocal))
  count <- function(index, select) tabulate(index[select], nbins = length(people))
  persons <- data.frame(Person = people, Self = count(i, edges$Self),
                        Given = count(i, !edges$Self), Received = count(j, !edges$Self),
                        MutualPartners = count(i, edges$Reciprocal))
  if (!is.null(peer_groups)) {
    groups <- mapping(peer_groups, people, "peer_groups")
    edges$PersonGroup <- unname(groups[edges$Person])
    edges$RaterGroup <- unname(groups[who])
    edges$CrossGroup <- edges$PersonGroup != edges$RaterGroup
    tab$WithinGroup <- sum(!edges$Self & !edges$CrossGroup)
    tab$AcrossGroups <- sum(edges$CrossGroup)
    persons$Group <- unname(groups[people])
    persons$GivenAcrossGroups <- count(i, edges$CrossGroup)
    persons$ReceivedAcrossGroups <- count(j, edges$CrossGroup)
  }
  rownames(edges) <- NULL
  out <- list(summary = tab, assignments = edges, by_person = persons)
  if (length(external)) {
    out$summary$BenchmarkScripts <- length(external)
    out$summary$BenchmarkAssignments <- nrow(benchmarks)
    out$by_person$BenchmarksGiven <- tabulate(match(benchmarks$RaterPerson, people), length(people))
    if (!is.null(peer_groups)) {
      benchmarks$RaterGroup <- unname(groups[benchmarks$RaterPerson])
      by_script <- split(benchmarks$RaterGroup, benchmarks$Person)
      out$summary$BenchmarksAcrossGroups <- sum(vapply(by_script, function(g) length(unique(g)) > 1L, logical(1)))
    }
    rownames(benchmarks) <- NULL
    out$benchmarks <- benchmarks
  }
  out
}
