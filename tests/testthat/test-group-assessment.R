ga_data <- function() {
  data.frame(Person = rep(c("a", "b"), each = 2L), Group = "pair",
             Criterion = c("S", "G"), Rater = rep(c("x", "y"), each = 2L),
             Score = c(1, 2, 0, 1), stringsAsFactors = FALSE)
}

ga_pair <- function(d = ga_data(), sd = .7, q = 3L) {
  .mfrm_ga_fixed(d, list(S = c(-.7, .45), G = c(-.35, .8)),
                 c(x = -.2, y = .2), "G", sd, theta_sd = 1.2, quad_points = q)
}

test_that("a single shared integral reproduces joint probabilities and posterior moments", {
  # Direct sum on the exact three-node normal rule. No engine routines.
  nodes <- c(-sqrt(3), 0, sqrt(3))
  weights <- c(1, 4, 1) / 6
  ix <- expand.grid(a = 1:3, b = 1:3, g = 1:3)
  a <- 1.2 * nodes[ix$a]
  b <- 1.2 * nodes[ix$b]
  prob <- function(x, first, second, y) {
    u <- exp(x - first)
    v <- u * exp(x - second)
    cbind(1, u, v)[, y + 1L] / (1 + u + v)
  }
  for (sd in c(0, .7)) {
    h <- sd * nodes[ix$g]
    w <- weights[ix$a] * weights[ix$b] * weights[ix$g] *
      prob(a + .2, -.7, .45, 1) * prob(a + h + .2, -.35, .8, 2) *
      prob(b - .2, -.7, .45, 0) * prob(b + h - .2, -.35, .8, 1)
    out <- ga_pair(sd = sd)
    expect_equal(out$logLik, log(sum(w)), tolerance = 1e-12)
    avg <- function(x) sum(w * x) / sum(w)
    varp <- function(x) avg((x - avg(x))^2)
    expect_equal(out$groups$eta, avg(h), tolerance = 1e-12)
    expect_equal(out$groups$eta_var, varp(h), tolerance = 1e-12)
    p <- out$persons
    for (i in 1:2) {
      t <- list(a, b)[[i]]
      expect_equal(c(p$theta[i], p$theta_var[i], p$phi[i], p$phi_var[i], p$theta_eta_cov[i]),
                   c(avg(t), varp(t), avg(t + h), varp(t + h), avg(t * h) - avg(t) * avg(h)),
                   tolerance = 1e-12)
    }
    if (sd > 0) expect_true(all(p$theta_eta_cov < 0))
  }
})

test_that("groups factor independently across interleaved rows and log probabilities stay finite", {
  d <- ga_data()
  e <- transform(d, Group = "other", Person = paste0(Person, "2"), Score = 2 - Score)
  pooled <- ga_pair(rbind(d, e)[c(7, 2, 5, 4, 1, 8, 3, 6), ])
  for (block in list(d, e)) {
    fit <- ga_pair(block)
    expect_equal(pooled$groups$logLik[match(fit$groups$Group, pooled$groups$Group)], fit$logLik)
    m <- match(fit$persons$Person, pooled$persons$Person)
    expect_equal(pooled$persons$phi[m], fit$persons$phi)
  }
  expect_equal(pooled$logLik, ga_pair(d)$logLik + ga_pair(e)$logLik)
  rare <- .mfrm_ga_fixed(d, list(S = c(800, 801), G = c(-800, -799)),
                         c(x = -.2, y = .2), "G", .5)
  expect_true(is.finite(rare$logLik) && rare$logLik < -1000)
})

test_that("unsupported assignments and invalid calibrations cannot change the target silently", {
  d <- ga_data()
  expect_error(ga_pair(transform(d, Group = c(1, 2, 1, 1))), "fixed group")
  expect_error(ga_pair(d[-1, ]), "individual and group")
  expect_error(ga_pair(transform(d, Rater = "z")), "severity")
  expect_error(ga_pair(transform(d, Score = 3)), "range")
  expect_error(ga_pair(transform(d, Score = 1.5)), "range")
  expect_error(ga_pair(transform(d, Score = NA)), "complete")
  expect_error(ga_pair(sd = -.1), "SDs")
  expect_error(ga_pair(q = 3.5), "order")
})
