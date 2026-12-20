# Fixed calibration for one shared activity per group. The input is a
# complete long-format rating table with zero-based scores. Each step
# includes criterion location (Jin & Eckes, 2024, doi:10.1111/jedm.12375).
.mfrm_ga_fixed <- function(data, steps, severity, group_criteria, group_sd,
                           theta_sd = 1, quad_points = 31L) {
  fields <- c("Person", "Group", "Criterion", "Rater", "Score")
  if (!is.data.frame(data) || !nrow(data) || anyDuplicated(names(data)) ||
      !all(fields %in% names(data)) || anyNA(data[fields])) {
    stop("Supply complete Person, Group, Criterion, Rater and Score columns.")
  }
  id <- function(x) {
    if (!is.atomic(x) || !is.null(dim(x)) || any(!nzchar(trimws(as.character(x))))) {
      stop("Identifiers must be nonempty vectors.")
    }
    as.character(x)
  }
  person <- id(data$Person)
  group <- id(data$Group)
  criterion <- id(data$Criterion)
  rater <- id(data$Rater)
  finite <- function(x) is.numeric(x) && is.null(dim(x)) && length(x) > 0L && all(is.finite(x))
  named <- function(x) !is.null(names(x)) && !anyNA(names(x)) &&
    all(nzchar(names(x))) && !anyDuplicated(names(x))
  if (!is.list(steps) || !named(steps) || !all(vapply(steps, finite, TRUE)) ||
      !all(criterion %in% names(steps)) || !finite(severity) || !named(severity) ||
      !all(rater %in% names(severity))) stop("Check named steps and rater severity.")
  y <- data$Score
  if (!finite(y) || any(y != floor(y) | y < 0 | y > lengths(steps)[criterion])) {
    stop("Score outside its declared criterion range.")
  }
  if (!is.character(group_criteria) || !all(group_criteria %in% names(steps))) {
    stop("Unknown group criteria.")
  }
  shared <- criterion %in% group_criteria
  people <- unique(person)
  by_person <- split(seq_along(person), match(person, people))
  membership <- group[match(people, person)]
  if (any(group != membership[match(person, people)])) {
    stop("Each person must belong to one fixed group.")
  }
  if (!all(people %in% person[shared] & people %in% person[!shared])) {
    stop("Each person needs individual and group ratings.")
  }
  scalar <- function(x) finite(x) && length(x) == 1L
  if (!scalar(group_sd) || group_sd < 0 || !scalar(theta_sd) || theta_sd <= 0 ||
      !scalar(quad_points) || quad_points != floor(quad_points)) {
    stop("Check population SDs and quadrature order.")
  }
  rule <- .testlet_gauss_hermite(quad_points)
  keep <- rule$weights > 0
  w <- log(rule$weights[keep])
  theta <- theta_sd * rule$nodes[keep]
  eta <- if (group_sd == 0) 0 else group_sd * rule$nodes[keep]
  log_prior <- if (group_sd == 0) 0 else w
  alpha <- unname(severity[rater])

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
