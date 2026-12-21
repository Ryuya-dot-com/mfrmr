# Fixed calibration for one shared activity per group. The input is a
# complete long-format rating table with zero-based scores. An optional
# Activity column identifies the shared occasion within each group. Each step
# includes criterion location (Jin & Eckes, 2024, doi:10.1111/jedm.12375).
.mfrm_ga_fixed <- function(data, steps, severity, group_criteria, group_sd,
                           theta_sd = 1, quad_points = 31L, verify_quadrature = TRUE,
                           repeated_ratings = c("review", "independent")) {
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
  rules <- .testlet_rules()
  axis <- function(n, sd) {
    if (sd == 0) return(list(nodes = 0, log_weights = 0))
    rule <- rules(n)
    list(nodes = sd * rule$nodes, log_weights = log(rule$weights))
  }
  alpha <- unname(severity[rater])
  evaluate <- function(order) {
    a <- axis(order[1L], theta_sd)
    b <- axis(order[2L], group_sd)
    .mfrm_ga_integrate(people, membership, by_person, y, steps, criterion, alpha, shared,
                       a$nodes, a$log_weights, b$nodes, b$log_weights)
  }
  order <- c(theta = unname(quad_points), eta = if (group_sd == 0) 1L else unname(quad_points))
  fit <- evaluate(order)
  # Fixed-order comparisons with an independent rule deliberately skip refinement.
  if (!verify_quadrature) {
    fit$quadrature_check <- list(stable = NA, order = order)
    return(fit)
  }
  values <- function(x) c(x$logLik, unlist(x$groups[-1L], use.names = FALSE),
                          unlist(x$persons[-(1:2)], use.names = FALSE))
  # Check one axis at a time so errors in the two integrals cannot cancel.
  repeat {
    # At the limit, compare against the interlaced even rule.
    probe <- ifelse(order == 243L, 242L, pmin(243L, 2L * order + 1L))
    probe[order == 1L] <- 1L
    delta <- order * 0
    refined <- FALSE
    for (i in which(order > 1L)) {
      trial <- order
      trial[i] <- probe[i]
      other <- evaluate(trial)
      delta[i] <- max(abs(values(fit) - values(other)))
      if (!is.finite(delta[i])) stop("Nonfinite quadrature result.")
      if (delta[i] > 1e-8 && probe[i] > order[i]) {
        fit <- other
        order <- trial
        refined <- TRUE
        break
      }
    }
    if (refined) next
    if (any(delta > 1e-8))
      stop("Group assessment quadrature is unstable at the maximum order.")
    break
  }
  fit$quadrature_check <- list(stable = TRUE, order = order, comparison = probe, max_change = delta)
  fit
}

.mfrm_ga_integrate <- function(people, membership, by_person, y, steps, criterion, alpha,
                               shared, theta, w, eta, log_prior) {

  # Integrate each member's ability conditional on each shared effect.
  member <- function(rows) {
    lp <- matrix(w, length(theta), length(eta))
    for (i in rows) {
      x <- theta - alpha[i]
      if (shared[i]) x <- outer(x, eta, "+")
      beta <- steps[[criterion[i]]]
      score_logit <- logit <- log_norm <- 0
      for (k in seq_along(beta)) {
        logit <- logit + x - beta[k]
        log_norm <- pmax(log_norm, logit) + log1p(exp(-abs(log_norm - logit)))
        if (y[i] == k) score_logit <- logit
      }
      lp <- lp + (score_logit - log_norm)
    }
    peak <- apply(lp, 2L, max)
    weights <- exp(sweep(lp, 2L, peak))
    mass <- colSums(weights)
    mu <- colSums(theta * weights) / mass
    list(loglik = peak + log(mass), mean = mu,
         variance = colSums((outer(theta, mu, "-")^2) * weights) / mass)
  }
  groups <- unique(membership)
  persons <- data.frame(Person = people, Group = membership, theta = 0, theta_var = 0,
                        theta_eta_cov = 0, phi = 0, phi_var = 0, stringsAsFactors = FALSE)
  result <- data.frame(Group = groups, logLik = 0, eta = 0, eta_var = 0, stringsAsFactors = FALSE)
  members <- split(seq_along(people), match(membership, groups))
  for (g in seq_along(groups)) {
    idx <- members[[g]]
    m <- lapply(by_person[idx], member)
    # One prior and one outer integral per group, regardless of its size.
    lp <- Reduce("+", lapply(m, `[[`, "loglik"), init = log_prior)
    if (!is.finite(max(lp))) stop("Nonfinite group log likelihood.")
    p <- exp(lp - max(lp))
    result$logLik[g] <- max(lp) + log(sum(p))
    p <- p / sum(p)
    result$eta[g] <- sum(p * eta)
    centered <- eta - result$eta[g]
    result$eta_var[g] <- sum(p * centered^2)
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
  list(logLik = sum(result$logLik), groups = result, persons = persons)
}
