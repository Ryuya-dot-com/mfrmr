# Compare fixed-order quadrature with adaptive integration for repeated binary pairs.
source("inst/validation/testlet-rsm/fit.R")

reference_loglik <- function(blocks, mixed) {
  # Scale a mixed pair's probability by four before taking powers, so the
  # outer integral stays well above its absolute error tolerance.
  scale <- if (mixed) 4 else 1
  block_probability <- function(theta) {
    integrand <- function(z) {
      eta <- theta + 0.8 * z
      second <- if (mixed) plogis(-eta) else plogis(eta)
      plogis(eta) * second * dnorm(z)
    }
    integrate(integrand, -12, 12, rel.tol = 1e-12, abs.tol = 1e-14)$value
  }
  outer <- function(theta) {
    probability <- vapply(theta, block_probability, numeric(1))
    (scale * probability)^blocks * dnorm(theta)
  }
  log(integrate(outer, -12, 12, rel.tol = 1e-11, abs.tol = 1e-14)$value) -
    blocks * log(scale)
}

orders <- c(31L, 61L, 121L, 241L)
rules <- lapply(orders, statmod::gauss.quad.prob, dist = "normal")
results <- lapply(c(3L, 10L, 30L), function(blocks) {
  patterns <- c("both_high", "mixed")
  ratings <- data.frame(person = rep(patterns, each = 2L * blocks),
                       block = rep(rep(seq_len(blocks), each = 2L), 2L),
                       score = c(rep(1L, 2L * blocks), rep(1:0, blocks)))
  input <- mfrm_testlet_data(ratings, "person", "score", "block", character(), 0:1)
  reference <- c(reference_loglik(blocks, FALSE), reference_loglik(blocks, TRUE))
  stopifnot(identical(input$persons, patterns))
  do.call(rbind, lapply(seq_along(rules), function(i) {
    fit <- mfrm_testlet_evaluate(input, c(0, 0.64, 1), rules[[i]])
    data.frame(blocks, pattern = patterns, nodes = orders[i], reference_loglik = reference,
               kernel_loglik = fit$person_loglik,
               absolute_error = abs(fit$person_loglik - reference))
  }))
})
results <- do.call(rbind, results)
stopifnot(all(is.finite(results$absolute_error)),
          max(results$absolute_error[results$nodes == max(orders)]) < 1e-7)
write.csv(results, "inst/validation/testlet-rsm/block-count.csv", row.names = FALSE)
print(aggregate(absolute_error ~ blocks + nodes, results, max), row.names = FALSE)
