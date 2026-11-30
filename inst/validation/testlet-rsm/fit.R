# Development-only RSM calibration. The input checks and boundary-aware optimizer
# come from mfrmr revision 641867d. The compiled likelihood is from the installed
# development package. Run from a session with mfrmr 0.4.0 or newer installed.
fit_testlet_rsm <- function(data, person, score, testlet, facets = character(),
                            score_levels, testlet_variance = NULL, quad_points = 31L,
                            refine = FALSE, inner_quad_points = quad_points) {
  orders <- c(quad_points, inner_quad_points)
  stopifnot(utils::packageVersion("mfrmr") >= "0.4.0",
            length(quad_points) == 1L, length(inner_quad_points) == 1L, is.numeric(orders),
            all(is.finite(orders)), all(orders >= 7L & orders <= 181L), all(orders == floor(orders)))
  if (!is.null(testlet_variance)) {
    stopifnot(is.numeric(testlet_variance), length(testlet_variance) == 1L,
              is.finite(testlet_variance), testlet_variance >= 0)
  }
  input <- mfrm_testlet_data(data, person, score, testlet, facets, score_levels)
  fit <- mfrm_testlet_fit(input, quad_points, 300L, testlet_variance, 16, refine = refine,
                          inner_order = inner_quad_points)
  nb <- ncol(input$design_X)
  steps <- fit$parameters[nb + seq_len(length(score_levels) - 1L)]
  # Free steps and a zero population mean map to the current centered-step RSM.
  location <- mean(steps)
  fit$steps <- steps - location
  fit$population_mean <- -location
  fit$person_variance <- tail(fit$parameters, 1L)
  fit$testlet_variance <- fit$parameters[length(fit$parameters) - 1L]
  fit$person <- data.frame(Person = input$persons, EAP = fit$moments[, 1L] - location,
                           ConditionalSD = fit$moments[, 2L])
  if (!fit$checks$NumericalReady || !fit$checks$InformationPositive ||
      fit$checks$EstimatedPersonVarianceBoundary) {
    fit$person[c("EAP", "ConditionalSD")] <- NA_real_
  }
  fit$facets <- list()
  at <- 0L
  for (f in facets) {
    basis <- input$basis[[f]]
    ix <- at + seq_len(ncol(basis))
    fit$facets[[f]] <- setNames(drop(basis %*% fit$parameters[ix]), rownames(basis))
    at <- at + ncol(basis)
  }
  fit
}

mfrm_testlet_data <- function(data, person, score, testlet, facets, score_levels) {
  if (!is.data.frame(data) || !nrow(data) || anyDuplicated(names(data))) stop("Supply a nonempty data frame with distinct column names.", call. = FALSE)
  roles <- list(person, score, testlet)
  if (any(!vapply(roles, function(x) is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x), logical(1))) ||
      length(unique(c(person, score, testlet))) != 3L || !is.character(facets) || anyNA(facets) ||
      anyDuplicated(facets) || any(facets %in% c(person, score))) stop("Declare distinct person/score/testlet columns and distinct fixed facets; testlet may also be a fixed facet.", call. = FALSE)
  columns <- unique(c(person, score, testlet, facets))
  if (!all(columns %in% names(data))) stop("Required rating columns are missing.", call. = FALSE)
  if (!is.numeric(score_levels) || is.complex(score_levels) || length(score_levels) < 2L ||
      any(!is.finite(score_levels)) || any(score_levels != floor(score_levels)) || any(diff(score_levels) != 1)) {
    stop("Declare consecutive integer score categories in increasing order.", call. = FALSE)
  }
  d <- data[columns]
  for (id in unique(c(person, testlet, facets))) {
    v <- d[[id]]
    if (!is.atomic(v) || !is.null(dim(v)) || anyNA(v) || any(!nzchar(trimws(as.character(v))))) stop("Identifiers must be complete and nonempty, including on missing-score rows.", call. = FALSE)
    d[[id]] <- as.character(v)
  }
  persons <- sort(unique(d[[person]])); labels <- sort(unique(d[[testlet]]))
  y <- d[[score]]
  if (!is.numeric(y) || is.complex(y) || !is.null(dim(y)) || any(!is.na(y) & !y %in% score_levels)) stop("Scores must be numeric declared categories or NA.", call. = FALSE)
  if (anyNA(y)) stop("Assigned scores are missing. Supply the observed ratings.", call. = FALSE)
  levels <- lapply(d[facets], function(x) sort(unique(x)))
  basis <- lapply(levels, function(x) {
    if (length(x) < 2L) stop("Each fixed facet needs at least two observed levels.", call. = FALSE)
    b <- qr.Q(qr(stats::contr.sum(length(x)))); dimnames(b) <- list(x, paste0("C", seq_len(ncol(b)))); b
  })
  y <- match(y, score_levels) - 1L
  X <- if (length(facets)) do.call(cbind, lapply(facets, function(f) basis[[f]][match(d[[f]], levels[[f]]), , drop = FALSE])) else matrix(numeric(), nrow(d), 0L)
  p <- match(d[[person]], persons); t <- match(d[[testlet]], labels)
  groups <- lapply(seq_along(persons), function(i) split(which(p == i), t[p == i]))
  if (length(persons) < 2 || !all(score_levels %in% d[[score]])) stop("Fitting requires multiple observed persons and every declared category.", call. = FALSE)
  if (sum(lengths(groups) >= 2) < 2 || sum(vapply(groups, function(g) any(lengths(g) >= 2), logical(1))) < 2) stop("Fitting requires multiple testlets and repeated within-testlet ratings in at least two persons.", call. = FALSE)
  if (qr(cbind(1, X))$rank < ncol(X) + 1) stop("Fixed-facet effects are aliased in the observed design.", call. = FALSE)
  # Integer level codes avoid collisions between user labels containing delimiters.
  key <- if (length(facets)) do.call(paste, c(lapply(facets, function(f) match(d[[f]], levels[[f]])), sep = ":")) else rep("1", nrow(d))
  designs <- unique(key); design <- match(key, designs); design_X <- X[match(designs, key), , drop = FALSE]
  nd <- length(designs); nc <- length(score_levels)
  cells <- lapply(groups, function(g) lapply(g, function(rows) {
    counts <- table(factor(design[rows] + y[rows] * nd, levels = seq_len(nd * nc)))
    data.frame(Cell = which(counts > 0), Count = as.integer(counts[counts > 0]))
  }))
  list(persons = persons, basis = basis, cells = cells, design_X = design_X,
       score_levels = score_levels)
}

mfrm_testlet_logsum_rows <- function(x) {
  largest <- do.call(pmax, lapply(seq_len(ncol(x)), function(j) x[, j]))
  largest + log(rowSums(exp(x - largest)))
}

mfrm_testlet_csr <- function(input, reuse_patterns = TRUE) {
  if (!is.null(input$.cpp_csr) && (reuse_patterns || is.null(input$.cpp_csr$pattern_counts)))
    return(input$.cpp_csr)
  p_counts <- lengths(input$cells)
  person_block_ptr <- c(0L, cumsum(as.integer(p_counts)))
  all_blocks <- unlist(input$cells, recursive = FALSE, use.names = FALSE)
  b_counts <- vapply(all_blocks, nrow, integer(1))
  pattern_counts <- NULL
  if (reuse_patterns && length(all_blocks)) {
    # Cells encode the full fixed-facet design and score. Counts distinguish
    # repeated ratings within a block from independent repeats of that block.
    keys <- vapply(all_blocks, function(b) paste(b$Cell, b$Count, sep = ":", collapse = ","), "")
    first <- !duplicated(keys)
    n_patterns <- sum(first)
    count_size <- as.double(n_patterns) * length(p_counts)
    # Keep the output within the original person count and the count table
    # within the number of occupied cells in the original block input.
    if (n_patterns <= length(p_counts) && n_patterns < length(keys) && count_size <= sum(b_counts)) {
      person <- rep.int(seq_along(p_counts), p_counts)
      index <- match(keys, keys[first]) + (person - 1) * n_patterns
      pattern_counts <- matrix(as.double(tabulate(index, count_size)), nrow = n_patterns)
      all_blocks <- all_blocks[first]
      b_counts <- b_counts[first]
      person_block_ptr <- seq.int(0L, length(all_blocks))
    }
  }
  block_entry_ptr <- c(0L, cumsum(b_counts))
  entry_cell <- if (length(all_blocks)) {
    as.integer(unlist(lapply(all_blocks, `[[`, "Cell"), use.names = FALSE)) - 1L
  } else {
    integer(0)
  }
  entry_count <- if (length(all_blocks)) {
    as.integer(unlist(lapply(all_blocks, `[[`, "Count"), use.names = FALSE))
  } else {
    integer(0)
  }
  list(
    pattern_counts = pattern_counts,
    person_block_ptr = person_block_ptr,
    block_entry_ptr = block_entry_ptr,
    entry_cell = entry_cell,
    entry_count = entry_count
  )
}

mfrm_testlet_kernel <- function(input, par, theta, rule, gradient = TRUE) {
  csr <- mfrm_testlet_csr(input)
  result <- mfrmr:::mfrm_cpp_testlet_kernel(
    input$design_X, length(input$score_levels) - 1L, par, theta,
    rule$nodes, rule$weights, gradient, seq_len(length(csr$person_block_ptr) - 1L),
    csr$person_block_ptr, csr$block_entry_ptr, csr$entry_cell, csr$entry_count)
  if (!is.null(csr$pattern_counts)) {
    by_person <- function(x) x %*% csr$pattern_counts
    result$loglik <- by_person(result$loglik)
    if (gradient) {
      result$theta_score <- by_person(result$theta_score)
      result$theta_curvature <- by_person(result$theta_curvature)
      npar <- dim(result$score)[3L]
      scores <- lapply(seq_len(npar), function(i)
        by_person(matrix(result$score[, , i], nrow = length(theta))))
      result$score <- array(unlist(scores, use.names = FALSE), c(dim(result$loglik), npar))
    }
  }
  result
}

mfrm_testlet_evaluate <- function(input, par, rule) {
  person_variance <- tail(par, 1L)
  theta <- sqrt(person_variance) * rule$nodes
  inner <- if (is.null(rule$inner)) rule else rule$inner
  kernel <- mfrm_testlet_kernel(input, par, theta, inner, gradient = TRUE)
  offset <- mfrmr:::row_max_fast(t(kernel$loglik))
  lw <- sweep(sweep(kernel$loglik, 2L, offset, "-"), 1L, log(rule$weights), "+")
  normalizer <- mfrm_testlet_logsum_rows(t(lw)); posterior <- exp(sweep(lw, 2L, normalizer, "-"))
  gradient <- vapply(seq_len(dim(kernel$score)[3]), function(a) sum(posterior * kernel$score[, , a]), numeric(1))
  if (length(par) > length(gradient)) {
    score <- if (person_variance > 0) kernel$theta_score * theta / (2 * person_variance) else
      .5 * (kernel$theta_score^2 + kernel$theta_curvature)
    gradient <- c(gradient, sum(posterior * score))
  }
  means <- colSums(theta * posterior)
  sds <- sqrt(colSums(sweep(matrix(theta, length(theta), ncol(posterior)), 2L, means, "-")^2 * posterior))
  normalizer <- offset + normalizer
  list(loglik = sum(normalizer), gradient = gradient, person_loglik = normalizer,
    moments = cbind(Estimate = means, ConditionalSD = sds))
}

mfrm_testlet_select_run <- function(runs) {
  values <- vapply(runs, `[[`, numeric(1), "value")
  at <- which.min(values)
  if (runs[[at]]$convergence != 0L && is.finite(values[at])) {
    slack <- 64 * .Machine$double.eps * max(1, abs(values[at]))
    eligible <- which(vapply(runs, function(x) isTRUE(x$convergence == 0L), logical(1)) &
      is.finite(values) & values <= values[at] + slack)
    if (length(eligible)) at <- eligible[which.min(values[eligible])]
  }
  at
}

mfrm_testlet_optimize_stage <- function(input, rule, start, nv, np, maxit,
                                        variance_max, person_variance_max,
                                        fixed_v, fixed_p, factr = 10) {
  fixed_at <- integer()
  if (!is.null(fixed_v)) { start[nv] <- fixed_v; fixed_at <- c(fixed_at, nv) }
  if (!is.null(fixed_p)) { start[np] <- fixed_p; fixed_at <- c(fixed_at, np) }
  free <- setdiff(seq_len(np), fixed_at)
  expand <- function(p) {
    z <- start; z[free] <- p
    # L-BFGS-B can evaluate a boundary a few floating-point units below zero.
    if (any(z[c(nv, np)] < -1e-12)) stop("Optimizer evaluated a negative variance.")
    z[c(nv, np)] <- pmax(0, z[c(nv, np)])
    z
  }
  previous <- value <- NULL
  evaluate <- function(p) {
    if (!identical(previous, p)) {
      value <<- mfrm_testlet_evaluate(input, expand(p), rule)
      previous <<- p + 0
    }
    value
  }
  fit <- stats::optim(start[free], function(p) -evaluate(p)$loglik,
    function(p) -evaluate(p)$gradient[free], method = "L-BFGS-B",
    lower = c(rep(-20, nv - 1), 0, 0)[free],
    upper = c(rep(20, nv - 1), variance_max, person_variance_max)[free],
    control = list(maxit = maxit, factr = factr, pgtol = 1e-7))
  fit$parameters <- expand(fit$par); fit$fixed_variance <- fixed_v
  fit$fixed_person_variance <- fixed_p
  fit
}

mfrm_testlet_fit <- function(input, order, maxit, fixed, variance_max,
    fixed_person = NULL, person_variance_max = 16, refine = FALSE, inner_order = order) {
  work_input <- input
  work_input$.cpp_csr <- mfrm_testlet_csr(input)
  rule <- statmod::gauss.quad.prob(order, dist = "normal")
  high <- statmod::gauss.quad.prob(2L * order + 1L, dist = "normal")
  if (inner_order != order) {
    rule$inner <- statmod::gauss.quad.prob(inner_order, dist = "normal")
    high$inner <- statmod::gauss.quad.prob(2L * inner_order + 1L, dist = "normal")
  }
  nb <- ncol(work_input$design_X); ns <- length(work_input$score_levels) - 1L; nv <- nb + ns + 1L
  np <- nv + 1L
  start <- c(rep(0, nb), seq(-.5, .5, length.out = ns), 0,
    if (is.null(fixed_person)) min(1, person_variance_max / 2) else fixed_person)
  optimize <- function(s, fixed_v, fixed_p) {
    mfrm_testlet_optimize_stage(work_input, rule, s, nv, np, maxit,
      variance_max, person_variance_max, fixed_v, fixed_p, factr = if (refine) .01 else 10)
  }
  local_runs <- function(fixed_p) {
    if (!is.null(fixed)) return(list(known = optimize(start, fixed, fixed_p)))
    zero <- optimize(start, 0, fixed_p)
    positive <- larger <- zero$parameters
    positive[nv] <- min(.5, variance_max / 2); larger[nv] <- min(2, variance_max * .8)
    if (is.null(fixed_p)) {
      positive[np] <- min(1, person_variance_max / 2)
      larger[np] <- min(4, person_variance_max * .8)
    }
    list(zero = zero, positive = optimize(positive, NULL, fixed_p),
      larger = optimize(larger, NULL, fixed_p))
  }
  runs <- if (!is.null(fixed_person)) local_runs(fixed_person) else
    c(setNames(local_runs(0), paste0("person_zero_", if (is.null(fixed)) c("zero", "positive", "larger") else "known")),
      local_runs(NULL))
  if (is.null(fixed_person) && !is.null(fixed)) {
    larger <- start; larger[np] <- min(4, person_variance_max * .8)
    runs$larger_person <- optimize(larger, fixed, NULL)
  }
  best <- runs[[mfrm_testlet_select_run(runs)]]; par <- best$parameters
  low <- mfrm_testlet_evaluate(work_input, par, rule); higher <- mfrm_testlet_evaluate(work_input, par, high)
  boundary <- is.null(fixed) && par[nv] == 0
  person_boundary <- is.null(fixed_person) && par[np] == 0
  free <- c(seq_len(nv - 1L), if (is.null(fixed) && !boundary) nv,
    if (is.null(fixed_person) && !person_boundary) np)
  score <- higher$gradient[free]
  projected <- max(abs(score), if (boundary) max(0, higher$gradient[nv]) else 0,
    if (person_boundary) max(0, higher$gradient[np]) else 0)
  bound <- any(abs(par[seq_len(nv - 1L)]) >= 20 - 1e-6) ||
    (is.null(fixed) && par[nv] >= variance_max - 1e-6) ||
    (is.null(fixed_person) && par[np] >= person_variance_max - 1e-6)
  gradient_at <- if (is.null(fixed_person)) seq_len(np) else seq_len(nv)
  differences <- c(LogLikDifference = abs(higher$loglik - low$loglik),
    GradientDifference = max(abs(higher$gradient[gradient_at] - low$gradient[gradient_at])),
    MomentDifference = max(abs(higher$moments - low$moments)))
  ready <- best$convergence == 0L && !bound && projected < 1e-5 &&
    all(is.finite(differences)) && all(differences < c(1e-6, 1e-5, 1e-6))
  covariance <- matrix(NA_real_, np, np); H <- matrix(NA_real_, length(free), length(free))
  if (ready) for (j in seq_along(free)) {
    h <- 1e-4 * (1 + abs(par[free[j]])); if (free[j] >= nv) h <- min(h, par[free[j]] / 4)
    step <- numeric(np); step[free[j]] <- h
    H[, j] <- -(mfrm_testlet_evaluate(work_input, par + step, high)$gradient[free] -
      mfrm_testlet_evaluate(work_input, par - step, high)$gradient[free]) / (2 * h)
  }
  H <- (H + t(H)) / 2
  eigenvalues <- if (all(is.finite(H))) eigen(H, symmetric = TRUE, only.values = TRUE)$values else NA_real_
  information <- all(is.finite(eigenvalues)) && min(eigenvalues) > 1e-7 && min(eigenvalues) / max(eigenvalues) > 1e-9
  if (information) covariance[free, free] <- solve(H)
  checks <- c(as.list(differences), list(MaxProjectedGradient = projected,
    VarianceScore = higher$gradient[nv], PersonVarianceScore = higher$gradient[np], Convergence = best$convergence,
    SearchBoundary = bound, EstimatedVarianceBoundary = boundary,
    EstimatedPersonVarianceBoundary = person_boundary,
    NumericalReady = ready, InformationPositive = information,
    MinInformationEigenvalue = min(eigenvalues)))
  list(parameters = par, covariance = covariance, loglik = higher$loglik, moments = higher$moments,
    person_loglik = higher$person_loglik, checks = checks, runs = runs,
    quadrature = c(ability = order, testlet = inner_order,
                   check_ability = 2L * order + 1L, check_testlet = 2L * inner_order + 1L))
}
