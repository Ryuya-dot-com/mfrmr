# Follow up only the record still unresolved at the prototype's maximum order.
source("inst/validation/testlet-rsm/quadrature-pilot/simulate.R")
out <- "inst/validation/testlet-rsm/quadrature-pilot"
trials <- read.csv(file.path(out, "attempts.csv"))
unresolved <- subset(trials, nodes == 121L & !usable)
stopifnot(nrow(unresolved) == 1L)
seed <- unresolved$seed
blocks <- unresolved$blocks
d <- cohort(seed, blocks)
input <- mfrm_testlet_data(d$ratings, "person", "score", "block", "criterion", 0:1)
input$.cpp_csr <- mfrm_testlet_csr(input)
clock <- proc.time()[["elapsed"]]
fit <- mfrm_testlet_fit(input, 181L, 300L, NULL, 16, refine = TRUE)
elapsed <- proc.time()[["elapsed"]] - clock
ck <- fit$checks
stopifnot(ck$NumericalReady, ck$InformationPositive, !ck$EstimatedVarianceBoundary,
          !ck$EstimatedPersonVarianceBoundary)
par <- fit$parameters
low <- readRDS(file.path(cache, sprintf("%d-%02d-031.rds", seed, blocks)))
stopifnot(identical(low$persons$person, input$persons))
recheck <- data.frame(seed, blocks, nodes = 181L, check_nodes = 363L, elapsed,
                      local_variance = par[3L], person_variance = par[4L],
                      contrast_se = sqrt(2 * fit$covariance[1L, 1L]),
                      ll_gap = ck$LogLikDifference, gradient_gap = ck$GradientDifference,
                      moment_gap = ck$MomentDifference, projected_gradient = ck$MaxProjectedGradient,
                      max_raw_eap_delta = max(abs(low$persons$coarse_eap - (fit$moments[, 1L] - par[2L]))),
                      max_raw_sd_delta = max(abs(low$persons$coarse_sd - fit$moments[, 2L])))
write.csv(recheck, file.path(out, "recheck.csv"), row.names = FALSE)

# Vary one axis at a time at the same fitted parameters.
marginal <- function(outer, inner) {
  a <- statmod::gauss.quad.prob(outer, dist = "normal")
  b <- statmod::gauss.quad.prob(inner, dist = "normal")
  theta <- sqrt(par[4L]) * a$nodes
  k <- mfrm_testlet_kernel(input, par, theta, b, gradient = FALSE)
  lw <- sweep(t(k$loglik), 2L, log(a$weights), "+")
  norm <- mfrm_testlet_logsum_rows(lw)
  w <- exp(lw - norm)
  eap <- drop(w %*% theta)
  sd <- sqrt(rowSums(w * sweep(matrix(theta, nrow(w), outer, byrow = TRUE), 1L, eap, "-")^2))
  c(loglik = sum(norm), setNames(eap, input$persons), setNames(sd, input$persons))
}
ref <- marginal(363L, 363L)
stopifnot(abs(ref[1L] - fit$loglik) < 1e-8)
axes <- expand.grid(outer = c(31L, 61L, 121L, 181L, 363L), inner = c(31L, 363L))
gaps <- t(vapply(seq_len(nrow(axes)), function(i) {
  diff <- abs(marginal(axes$outer[i], axes$inner[i]) - ref)
  p <- seq_along(input$persons)
  c(loglik = unname(diff[1]), max_eap = max(diff[1L + p]), max_sd = max(diff[1L + length(p) + p]))
}, numeric(3)))
write.csv(cbind(axes, gaps), file.path(out, "axis-errors.csv"), row.names = FALSE)
print(recheck, row.names = FALSE, digits = 4)
print(cbind(axes, gaps), row.names = FALSE, digits = 4)
