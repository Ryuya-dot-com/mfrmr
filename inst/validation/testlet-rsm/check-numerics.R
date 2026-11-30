source("inst/validation/testlet-rsm/fit.R")
source("inst/validation/rater-inference/rating-generators.R")

# A direct joint density sum uses the original rows and separate coordinates
# for ability and both occasion effects. Labels are reused across persons.
small <- data.frame(id = rep(c("p1", "p2"), c(4, 3)),
                    essay = c("A", "A", "B", "B", "B", "A", "B"),
                    rater = c("a", "b", "a", "b", "b", "a", "a"),
                    y = c(2, 2, 0, 1, 0, 2, 1))
input <- mfrm_testlet_data(small, "id", "y", "essay", "rater", 0:2)
rule <- statmod::gauss.quad.prob(61, dist = "normal")
severity <- c(a = -.3, b = .3)
steps <- c(-.55, .9)
beta <- drop(crossprod(input$basis$rater, severity))
nodes <- seq(-9, 9, by = .3)
grid <- expand.grid(theta = nodes, A = nodes, B = nodes)
mass <- with(grid, dnorm(theta)*dnorm(A)*dnorm(B)) * .3^3
joint <- function(d, v) {
  pr <- mass
  for (i in seq_len(nrow(d))) {
    eta <- 1.1*grid$theta + sqrt(v)*grid[[d$essay[i]]] - severity[d$rater[i]]
    m1 <- exp(eta - steps[1])
    m2 <- exp(2*eta - sum(steps))
    pr <- pr * switch(as.character(d$y[i]), "0" = 1, "1" = m1, "2" = m2)/(1 + m1 + m2)
  }
  log(sum(pr))
}
errors <- numeric()
for (v in c(0, 1e-6, .64)) {
  par <- c(beta, steps, v, 1.1^2)
  ev <- mfrm_testlet_evaluate(input, par, rule)
  reference <- vapply(split(small, small$id), joint, numeric(1), v = v)
  errors[paste0("person_joint_ll_v", v)] <- max(abs(ev$person_loglik - reference))
}
# Positive variance uses ordinary derivatives and zero uses the right derivative.
for (v in c(0, .64)) {
  par <- c(beta, steps, v, 1.1^2)
  grad <- mfrm_testlet_evaluate(input, par, rule)$gradient
  ll <- function(z) mfrm_testlet_evaluate(input, z, rule)$loglik
  fd <- vapply(seq_along(par), function(i) {
    step <- numeric(length(par))
    step[i] <- 1e-5
    if (v == 0 && i == length(par) - 1L) {
      (-3*ll(par) + 4*ll(par + step) - ll(par + 2*step))/(2*step[i])
    } else (ll(par + step) - ll(par - step))/(2*step[i])
  }, numeric(1))
  errors[paste0("gradient_v", v)] <- max(abs(grad - fd))
}
stopifnot(max(errors[1:3]) < 1e-8, max(errors[4:5]) < 1e-6)

# A deliberately coarse inner grid must affect this large-variance example.
split_rule <- rule
split_rule$inner <- statmod::gauss.quad.prob(7L, dist = "normal")
par <- c(beta, steps, 4, 1.1^2)
conditional <- mfrm_testlet_kernel(input, par, 1.1 * rule$nodes, split_rule$inner, gradient = FALSE)
explicit <- log(colSums(exp(conditional$loglik) * rule$weights))
asymmetric <- mfrm_testlet_evaluate(input, par, split_rule)$person_loglik
symmetric <- mfrm_testlet_evaluate(input, par, rule)$person_loglik
stopifnot(max(abs(explicit - asymmetric)) < 1e-12, max(abs(symmetric - asymmetric)) > 1e-5)

facets <- c("Rater", "Criterion")
for (panel in c("complete", "weak")) {
  d <- halo_ratings("RSM", panel, .8, 4200001L)
  ordinary <- mfrmr::fit_mfrm(d, "Person", facets, "Score", rating_min = 0L, rating_max = 2L,
                              control = list(quad_points = 61L, mml_integration = "fixed"))
  # Shuffling also exercises coordinate alignment across the two fits.
  set.seed(101L)
  zero <- fit_testlet_rsm(d[sample.int(nrow(d)), ], "Person", "Score", "Rater", facets, 0:2,
                          testlet_variance = 0, quad_points = 61L)
  stopifnot(ordinary$readiness$ready, zero$checks$NumericalReady, zero$checks$InformationPositive)
  a <- ordinary$person$EAP[match(zero$person$Person, ordinary$person$Person)]
  estimates <- unlist(zero$facets, use.names = FALSE)
  ordinary_facets <- coef(ordinary, type = "facets")[c("Rater:R1", "Rater:R2", paste0("Criterion:C", 1:3))]
  differences <- c(ll = abs(zero$loglik - ordinary$loglik), EAP = max(abs(a - zero$person$EAP)),
                   facets = max(abs(estimates - ordinary_facets)),
                   steps = max(abs(zero$steps - ordinary$steps$Estimate)),
                   variance = abs(zero$person_variance - ordinary$population$variance),
                   mean = unname(abs(zero$population_mean - ordinary$population$coefficients[1])))
  stopifnot(all(is.finite(differences)), max(differences) < 1e-5)
  errors[paste(panel, names(differences), sep = "_")] <- differences
}
# In both invalid layouts, the retained rows cannot separate the two variances.
bad_layout <- function(labels) {
  small$essay <- labels
  message <- tryCatch({
    fit_testlet_rsm(small, "id", "y", "essay", "rater", 0:2)
    ""
  }, error = conditionMessage)
  stopifnot(grepl("multiple testlets and repeated", message, fixed = TRUE))
}
bad_layout(small$id)
bad_layout(seq_len(nrow(small)))

# Unequal blocks and repeated rows share a pattern only when the scored facet
# cells AND their counts agree. Exercise both variance boundaries and the
# one-pattern case, where R might otherwise drop a matrix dimension.
layout <- expand.grid(rater = c("A", "B"), block = 1:4, id = 1:12,
                      stringsAsFactors = FALSE)
layout$y <- (layout$id + layout$block + as.integer(layout$rater == "B")) %% 3L
layout <- rbind(layout, subset(layout, block == 2L & rater == "A"))
layout <- subset(layout, !(id == 1 & block == 3))
one <- expand.grid(y = 0:2, block = 1:3, id = 1:2)
stopifnot(is.null(mfrm_testlet_csr(input)$pattern_counts))
for (design in list(mfrm_testlet_data(layout, "id", "y", "block", "rater", 0:2),
                    mfrm_testlet_data(one, "id", "y", "block", character(), 0:2))) {
  raw <- design
  design$.cpp_csr <- mfrm_testlet_csr(design)
  raw$.cpp_csr <- mfrm_testlet_csr(design, reuse_patterns = FALSE)
  stopifnot(!is.null(design$.cpp_csr$pattern_counts), is.null(raw$.cpp_csr$pattern_counts))
  for (v in c(0, 1e-6, 0.64)) for (p in c(0, 1.21)) {
    par <- c(rep(0.25, ncol(design$design_X)), steps, v, p)
    at <- function(d) mfrm_testlet_evaluate(d, par, rule)
    stopifnot(max(abs(unlist(at(design)) - unlist(at(raw)))) < 1e-8)
    for (grad in c(FALSE, TRUE)) {
      ref <- mfrm_testlet_kernel(raw, par, 0, rule, gradient = grad)
      fast <- mfrm_testlet_kernel(design, par, 0, rule, gradient = grad)
      stopifnot(isTRUE(all.equal(ref, fast, tolerance = 1e-8)))
    }
  }
}
result <- data.frame(check = names(errors), absolute_error = unname(errors))
write.csv(result, "inst/validation/testlet-rsm/numerics.csv", row.names = FALSE)
print(result, row.names = FALSE, digits = 4)
