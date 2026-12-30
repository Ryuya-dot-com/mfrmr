# Fixed calibration for one shared activity per group. The input is a
# complete long-format rating table with zero-based scores. An optional
# Activity column identifies the shared occasion within each group. Each step
# includes criterion location (Jin & Eckes, 2024, doi:10.1111/jedm.12375).
.mfrm_ga_fixed <- function(data, steps, severity, group_criteria, group_sd,
                           theta_sd = 1, quad_points = 31L, verify_quadrature = TRUE,
                           repeated_ratings = c("review", "independent"), variance_score = FALSE) {
  repeated_ratings <- match.arg(repeated_ratings)
  fields <- c("Person", "Group", "Criterion", "Rater", "Score")
  if (is.data.frame(data)) data <- as.data.frame(data)
  if (!is.data.frame(data) || !nrow(data) || anyDuplicated(names(data)) ||
      !all(fields %in% names(data)) || anyNA(data[fields])) {
    stop("Supply complete Person, Group, Criterion, Rater and Score columns.")
  }
  id <- function(x) {
    if (!is.atomic(x) || !is.null(dim(x)) || anyNA(x) ||
        (is.numeric(x) && any(!is.finite(x)))) {
      stop("Identifiers must be nonempty vectors.")
    }
    label <- trimws(as.character(x))
    if (anyNA(label) || any(!nzchar(label))) stop("Identifiers must be nonempty vectors.")
    if (anyDuplicated(label[!duplicated(x)]))
      stop("Distinct identifiers collapse to the same label. Supply unambiguous character IDs.")
    label
  }
  person <- id(data$Person)
  group <- id(data$Group)
  criterion <- id(data$Criterion)
  rater <- id(data$Rater)
  finite <- function(x) is.numeric(x) && !is.object(x) && is.null(dim(x)) && length(x) > 0L && all(is.finite(x))
  named <- function(x) !is.null(names(x)) && !anyNA(names(x)) &&
    all(nzchar(trimws(names(x)))) && !anyDuplicated(trimws(names(x)))
  if (!is.list(steps) || !named(steps) || !all(vapply(steps, finite, TRUE)) ||
      !finite(severity) || !named(severity)) stop("Check named steps and rater severity.")
  names(steps) <- trimws(names(steps))
  names(severity) <- trimws(names(severity))
  if (!all(criterion %in% names(steps)) || !all(rater %in% names(severity)))
    stop("Check named steps and rater severity.")
  y <- data$Score
  if (!finite(y) || any(y != floor(y) | y < 0 | y > lengths(steps)[criterion])) {
    stop("Score outside its declared criterion range.")
  }
  if (!is.character(group_criteria) || !all(trimws(group_criteria) %in% names(steps))) {
    stop("Unknown group criteria.")
  }
  shared <- criterion %in% trimws(group_criteria)
  people <- unique(person)
  by_person <- split(seq_along(person), match(person, people))
  membership <- group[match(people, person)]
  if (any(group != membership[match(person, people)])) {
    stop("Each person must belong to one fixed group.")
  }
  if (!all(people %in% person[shared] & people %in% person[!shared])) {
    stop("Each person needs individual and group ratings.")
  }
  if ("Activity" %in% names(data)) {
    if (!is.null(dim(data[["Activity"]]))) stop("Activity must be an identifier vector.")
    activity <- id(data[["Activity"]][shared])
    if (any(activity != activity[match(group[shared], group[shared])]))
      stop("Only one shared activity per group is supported.")
  }
  if (repeated_ratings == "review" && anyDuplicated(data.frame(person, criterion, rater)))
    stop("Repeated rating cells require review. Use repeated_ratings = 'independent' only for independent repeats.")
  scalar <- function(x) finite(x) && length(x) == 1L
  if (!scalar(group_sd) || group_sd < 0 || !scalar(theta_sd) || theta_sd <= 0 ||
      !scalar(quad_points) || quad_points != floor(quad_points)) {
    stop("Check population SDs and quadrature order.")
  }
  if (!isTRUE(verify_quadrature) && !isFALSE(verify_quadrature))
    stop("verify_quadrature must be TRUE or FALSE.")
  if (!isTRUE(variance_score) && !isFALSE(variance_score))
    stop("variance_score must be TRUE or FALSE.")
  rules <- .testlet_rules()
  axis <- function(n, sd, node_sd = sd, extend = FALSE) {
    if (sd == 0) return(list(nodes = 0, log_weights = 0))
    rule <- rules(n)
    base <- nodes <- node_sd * rule$nodes
    log_weights <- log(rule$weights)
    # Change spacing, not the target normal density. Do not renormalize:
    # its normalizing constant contributes to the marginal likelihood.
    if (node_sd != sd) {
      if (extend) {
        # Stretch the tails without coarsening the centre. For x = z + c*z^3
        # the change of variables contributes dx/dz = 1 + 3*c*z^2.
        stretch <- (min(sd / node_sd, sqrt(2)) - 1) * (base / max(base))^2
        nodes <- base * (1 + stretch)
        log_weights <- log_weights + log1p(3 * stretch)
      }
      log_weights <- log_weights + stats::dnorm(nodes, sd = sd, log = TRUE) -
        stats::dnorm(base, sd = node_sd, log = TRUE)
    }
    list(nodes = nodes, log_weights = log_weights)
  }
  alpha <- unname(severity[rater])
  node_sd <- if (verify_quadrature) min(1, theta_sd) else theta_sd
  integrate <- .mfrm_ga_integrate
  if (variance_score) integrate <- function(...) .mfrm_ga_integrate(..., variance_score = TRUE)
  evaluate <- function(order, extend = FALSE) {
    a <- axis(order[1L], theta_sd, node_sd, extend)
    b <- axis(order[2L], group_sd)
    integrate(people, membership, by_person, y, steps, criterion, alpha, shared,
              a$nodes, a$log_weights, b$nodes, b$log_weights)
  }
  initial <- c(theta = unname(quad_points), eta = if (group_sd == 0) 1L else unname(quad_points))
  order <- initial
  fit <- evaluate(order)
  # Fixed-order comparisons with an independent rule deliberately skip refinement.
  if (!verify_quadrature) {
    fit$quadrature_check <- list(stable = NA, order = order)
    return(fit)
  }
  values <- function(x) c(x$logLik, unlist(x$groups[-1L], use.names = FALSE),
                          unlist(x$persons[-(1:2)], use.names = FALSE),
                          if (variance_score) c(x$variance_score, colSums(x$variance_score)))
  tolerance <- 1e-8
  # Check one axis at a time so errors in the two integrals cannot cancel.
  repeat {
    # At the limit, compare against the interlaced even rule.
    probe <- ifelse(order == 243L, 242L, pmin(243L, 2L * order + 1L))
    probe[order == 1L] <- 1L
    delta <- order * 0
    joint <- NA_real_
    current <- values(fit)
    change <- function(other) {
      difference <- max(abs(current - values(other)))
      if (!is.finite(difference)) stop("Nonfinite quadrature result.")
      difference
    }
    refined <- FALSE
    for (i in which(order > 1L)) {
      trial <- order
      trial[i] <- probe[i]
      other <- evaluate(trial)
      delta[i] <- change(other)
      if (delta[i] > tolerance && probe[i] > order[i]) {
        fit <- other
        order <- trial
        refined <- TRUE
        break
      }
    }
    if (refined) next
    stable <- all(delta <= tolerance)
    if (stable && order[2L] > 1L) {
      # Same-direction errors can add even when each axis passes alone.
      both <- evaluate(probe)
      joint <- change(both)
      stable <- joint <= tolerance
      if (!stable && any(probe > order)) {
        # A 242-point probe at the upper limit is a check, never a downgrade.
        order <- pmax(order, probe)
        fit <- if (all(order == probe)) both else evaluate(order)
        next
      }
    }
    # At the limit, 242 and 243 nodes cover almost the same range.
    # A wider range tests for apparent agreement caused by missing tails.
    range_change <- NA_real_
    if (stable && order[1L] == 243L && node_sd < theta_sd) {
      range_change <- change(evaluate(order, extend = TRUE))
      stable <- range_change <= tolerance
    }
    if (stable) break
    # A posterior far into the tail can lie outside the narrower grid.
    # Retry at the population scale with the same acceptance criteria.
    if (node_sd == theta_sd) stop("Group assessment quadrature is unstable at the maximum order.")
    node_sd <- theta_sd
    order <- initial
    fit <- evaluate(order)
  }
  fit$quadrature_check <- list(stable = TRUE, order = order, comparison = probe,
                               max_change = delta, joint_change = joint,
                               range_change = range_change, theta_node_sd = node_sd)
  fit
}

.mfrm_ga_integrate <- function(people, membership, by_person, y, steps, criterion, alpha,
                               shared, theta, w, eta, log_prior, variance_score = FALSE) {

  # Integrate each member's ability conditional on each shared effect.
  member <- function(rows) {
    lp <- matrix(w, length(theta), length(eta))
    if (variance_score) u <- info <- shared_u <- shared_info <- 0
    last <- NULL
    for (i in rows) {
      # Equal steps, severity and loading give the same category curve.
      # Retain just the last curve on this grid, including its derivatives.
      beta <- steps[[criterion[i]]]
      if (is.null(last) || shared[i] != shared[last] || y[i] != y[last] ||
          !identical(alpha[i], alpha[last], num.eq = FALSE) ||
          !identical(beta, steps[[criterion[last]]], num.eq = FALSE)) {
        x <- theta - alpha[i]
        if (shared[i]) x <- outer(x, eta, "+")
        score_logit <- logit <- log_norm <- 0
        if (variance_score) expected <- spread <- 0
        for (k in seq_along(beta)) {
          logit <- logit + x - beta[k]
          log_norm <- pmax(log_norm, logit) + log1p(exp(-abs(log_norm - logit)))
          if (variance_score) {
            # Update the category mean and variance as each mass enters the sum.
            prob <- exp(logit - log_norm)
            diff <- k - expected
            spread <- (1 - prob) * (spread + prob * diff^2)
            expected <- expected + prob * diff
          }
          if (y[i] == k) score_logit <- logit
        }
        last <- i
      }
      lp <- lp + (score_logit - log_norm)
      if (variance_score) {
        residual <- y[i] - expected
        u <- u + residual
        info <- info + spread
        if (shared[i]) {
          shared_u <- shared_u + residual
          shared_info <- shared_info + spread
        }
      }
    }
    peak <- apply(lp, 2L, max)
    weights <- exp(sweep(lp, 2L, peak))
    mass <- colSums(weights)
    mu <- colSums(theta * weights) / mass
    out <- list(loglik = peak + log(mass), mean = mu,
                variance = colSums((outer(theta, mu, "-")^2) * weights) / mass)
    if (variance_score) {
      # A normal variance derivative integrates half the second location
      # derivative, including the right derivative at zero variance.
      avg <- function(z) colSums(weights * z) / mass
      out$theta_second <- avg(u^2 - info)
      out$eta_first <- avg(shared_u)
      out$eta_second <- avg(shared_u^2 - shared_info)
    }
    out
  }
  groups <- unique(membership)
  persons <- data.frame(Person = people, Group = membership, theta = 0, theta_var = 0,
                        theta_eta_cov = 0, phi = 0, phi_var = 0, stringsAsFactors = FALSE)
  result <- data.frame(Group = groups, logLik = 0, eta = 0, eta_var = 0, stringsAsFactors = FALSE)
  if (variance_score)
    scores <- matrix(0, length(groups), 2L, dimnames = list(groups, c("theta_variance", "group_variance")))
  members <- split(seq_along(people), match(membership, groups))
  previous <- NULL
  for (g in seq_along(groups)) {
    idx <- members[[g]]
    m <- vector("list", length(idx))
    for (j in seq_along(idx)) {
      rows <- by_person[[idx[j]]]
      # Conditional on eta, a member's integral depends only on these
      # ordered inputs. Every member still contributes to the group product.
      pattern <- list(criterion[rows], alpha[rows], shared[rows], y[rows])
      if (!identical(pattern, previous, num.eq = FALSE)) {
        previous_result <- member(rows)
        previous <- pattern
      }
      m[[j]] <- previous_result
    }
    # One prior and one outer integral per group, regardless of its size.
    lp <- Reduce("+", lapply(m, `[[`, "loglik"), init = log_prior)
    if (!is.finite(max(lp))) stop("Nonfinite group log likelihood.")
    p <- exp(lp - max(lp))
    result$logLik[g] <- max(lp) + log(sum(p))
    p <- p / sum(p)
    result$eta[g] <- sum(p * eta)
    centered <- eta - result$eta[g]
    result$eta_var[g] <- sum(p * centered^2)
    if (variance_score) {
      # The shared displacement acts on every member. Count each pair of
      # first derivatives twice in the second derivative of their product.
      first <- second <- individual <- 0
      for (part in m) {
        individual <- individual + part$theta_second
        second <- second + part$eta_second + 2 * first * part$eta_first
        first <- first + part$eta_first
      }
      scores[g, ] <- c(sum(p * individual), sum(p * second)) / 2
    }
    for (j in seq_along(idx)) {
      a <- idx[j]
      mu <- m[[j]]$mean
      persons$theta[a] <- sum(p * mu)
      delta <- mu - persons$theta[a]
      persons$theta_var[a] <- sum(p * (m[[j]]$variance + delta^2))
      persons$theta_eta_cov[a] <- sum(p * delta * centered)
      persons$phi[a] <- persons$theta[a] + result$eta[g]
      persons$phi_var[a] <- sum(p * (m[[j]]$variance + (delta + centered)^2))
    }
  }
  fit <- list(logLik = sum(result$logLik), groups = result, persons = persons)
  if (variance_score) fit$variance_score <- scores
  fit
}
