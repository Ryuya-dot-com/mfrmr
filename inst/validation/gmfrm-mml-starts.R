# Rebuild the small offline reference from the repository root with base R.
# The response probability is plogis(slope * (ability - difficulty)).
ratings <- function(patterns, counts, design) {
  rows <- lapply(seq_along(counts), function(i) {
    pattern <- patterns[[i]]
    panel <- design[match(names(pattern), design$Item), , drop = FALSE]
    panel$Score <- unname(pattern)
    rows <- panel[rep(seq_along(pattern), counts[i]), , drop = FALSE]
    rows$Person <- rep(sum(head(counts, i - 1L)) + seq_len(counts[i]), each = length(pattern))
    rows
  })
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

log_mass <- function(response, slope, difficulty) {
  signed <- 2 * unname(response) - 1
  value <- integrate(function(theta) {
    log_p <- dnorm(theta, log = TRUE)
    for (j in seq_along(signed)) {
      log_p <- log_p + plogis(signed[j] * slope[j] * (theta - difficulty[j]), log.p = TRUE)
    }
    exp(log_p)
  }, -Inf, Inf, rel.tol = 1e-11, abs.tol = 1e-13)
  stopifnot(value$abs.error < 1e-9 * value$value)
  log(value$value)
}

# Six free parameters. Cross all task/rater cells and include every score
# pattern with its complement, so that zero locations are a useful cross-check.
design <- data.frame(Item = letters[1:4], Task = c("A", "B", "A", "B"),
                     Rater = c("X", "X", "Y", "Y"))
patterns <- apply(expand.grid(rep(list(0:1), 4L)), 1L, setNames, design$Item,
                  simplify = FALSE)
counts <- c(5L, 2L, 2L, 2L, 5L)[vapply(patterns, sum, 0) + 1L]
cross_nll <- function(x) {
  location <- c(x[1L], -x[1L])[match(design$Task, c("A", "B"))] +
    x[2:3][match(design$Rater, c("X", "Y"))]
  slope <- exp(c(x[4L], -x[4L])[match(design$Task, c("A", "B"))] +
                 x[5:6][match(design$Rater, c("X", "Y"))])
  -sum(counts * vapply(patterns, log_mass, 0, slope, location))
}
starts <- list(c(.1, -.2, .15, .2, -.5, .3), c(-.1, .2, -.15, -.2, .7, -.3))
ref <- lapply(starts, function(x) optim(x, cross_nll, method = "BFGS",
  control = list(reltol = 1e-13, ndeps = rep(1e-5, 6L))))
log_slope <- optimize(function(a) cross_nll(c(0, 0, 0, 0, a, a)), c(-1, 1), tol = 1e-10)$minimum
at <- c(0, 0, 0, 0, log_slope, log_slope)
hessian <- function(h) optimHess(at, cross_nll, control = list(ndeps = rep(h, 6L)))
h <- hessian(.0005)
stopifnot(all(vapply(ref, function(x) x$convergence == 0 && max(abs(x$par - at)) < 5e-6, TRUE)),
          min(eigen(h, symmetric = TRUE, only.values = TRUE)$values) > 0,
          max(abs(h - hessian(.001))) < 1e-4)
slopes <- exp(c(at[4L], -at[4L], at[5:6]))
crossed <- list(data = ratings(patterns, counts, design), starts = starts,
  slopes = slopes, loglik = -cross_nll(at),
  model_se = slopes * sqrt(diag(solve(h)))[c(4L, 4L, 5L, 6L)])

# Three response patterns suffice for two separated, positive local maxima.
difficulty <- c(A = -2.5, B = -.5, C = .5)
patterns <- list(c(A = 0, B = 0), c(B = 0, C = 0), c(A = 1, B = 0, C = 0))
counts <- c(4L, 19L, 6L)
ll <- function(a) sum(counts * vapply(patterns, function(y)
  log_mass(y, rep(a, length(y)), difficulty[names(y)]), 0))
peaks <- lapply(list(c(.05, .55), c(.85, 1.8)), function(bracket) {
  a <- optimize(ll, bracket, maximum = TRUE, tol = 1e-10)$maximum
  information <- function(h) (2 * ll(a) - ll(a - h) - ll(a + h)) / h^2
  info <- information(.00025)
  stopifnot(a > bracket[1L] + .01, a < bracket[2L] - .01,
            info > 0, abs(info - information(.0005)) < 1e-4)
  c(slope = a, loglik = ll(a), model_se = 1 / sqrt(info))
})
two_peaks <- list(data = ratings(patterns, counts, data.frame(Item = names(difficulty), Rater = "R")),
  difficulty = difficulty, starts = log(c(.5, 2.4)), peaks = do.call(rbind, peaks))
stopifnot(diff(two_peaks$peaks[, "loglik"]) < -.05)

# One binary score per person at difficulty zero has marginal probability 1/2
# for every slope because the population density is symmetric.
flat <- list(data = data.frame(Person = 1:12, Item = "A", Rater = "R", Score = rep(0:1, 6)),
             difficulty = c(A = 0), starts = log(c(.5, 2)), loglik = -12 * log(2))
saveRDS(list(reference = list(method = "Normal-weighted logistic probabilities, stats::integrate",
                              R = as.character(getRversion())),
             crossed = crossed, two_peaks = two_peaks, flat = flat),
        "tests/testthat/fixtures/gmfrm-mml-starts.rds", version = 2L)
