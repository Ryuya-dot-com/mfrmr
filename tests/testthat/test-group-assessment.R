ga_data <- function() {
  data.frame(Person = rep(c("a", "b"), each = 2L), Group = "pair",
             Criterion = c("S", "G"), Rater = rep(c("x", "y"), each = 2L),
             Score = c(1, 2, 0, 1), stringsAsFactors = FALSE)
}

ga_pair <- function(d = ga_data(), sd = .7, q = 3L) {
  .mfrm_ga_fixed(d, list(S = c(-.7, .45), G = c(-.35, .8)),
                 c(x = -.2, y = .2), "G", sd, theta_sd = 1.2, quad_points = q,
                 verify_quadrature = FALSE)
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

test_that("variance scores include every pair of members within a shared activity", {
  a <- ga_data()
  b <- transform(a, Person = paste0(Person, "2"), Group = "other", Score = 2 - Score)
  d <- rbind(a, b, transform(b[1:2, ], Person = "c2", Score = c(2, 3)))
  fit <- function(v, w, data = d, score = TRUE) {
    .mfrm_ga_fixed(data, list(S = c(-.7, .45), G = c(-1, .2, .8)),
                   c(x = -.2, y = .2), "G", sqrt(w), sqrt(v), variance_score = score)
  }
  expect_error(fit(1, 0, score = NA), "variance_score")
  expect_null(fit(1, 0, score = FALSE)$variance_score)
  f <- fit(1.44, .49)
  # Independent identity from the second moments at positive variances.
  person <- f$persons
  group <- f$groups
  idx <- match(person$Group, group$Group)
  dv <- rowsum(person$theta_var + person$theta^2 - 1.44, idx, reorder = FALSE) / (2 * 1.44^2)
  dw <- (group$eta_var + group$eta^2 - .49) / (2 * .49^2)
  expect_lt(max(abs(f$variance_score - cbind(dv, dw))), 1e-8)
  reverse <- fit(1.44, .49, d[nrow(d):1, ])
  expect_equal(reverse$variance_score[group$Group, ], f$variance_score, tolerance = 1e-11)
  # All shared responses are successes, so the group score must include
  # the cross-products even when the shared variance is exactly zero.
  d$Score <- ifelse(d$Criterion == "G", 1, 0)
  rare <- .mfrm_ga_fixed(d, list(S = 800, G = 800), c(x = 0, y = 0), "G", 0,
                         variance_score = TRUE)
  expect_equal(unname(rare$variance_score), cbind(c(1, 1.5), c(2, 4.5)), tolerance = 1e-10)
})

test_that("the group variance score is continuous down to its right derivative", {
  d <- expand.grid(Criterion = paste0("C", 1:5), Person = c("a", "b"), Rater = c("x", "y"))
  d$Group <- "pair"
  d$Score <- c(4, 4, 4, 4, 4, 4, 3, 3, 1, 2, 4, 3, 2, 3, 1, 1, 2, 1, 0, 0)
  steps <- setNames(lapply(0:4, function(i) seq(-1.75, -.25, .5) + .5 * i), paste0("C", 1:5))
  # Independent uniform-grid integration at zero and at variance 1e-12.
  for (w in c(0, 1e-12)) {
    f <- .mfrm_ga_fixed(d, steps, c(x = -.5, y = .5), c("C4", "C5"), sqrt(w),
                         sqrt(4.67), variance_score = TRUE)
    expect_lt(abs(f$variance_score[1, "group_variance"] + 1.86144934895), 1e-9)
  }
})

test_that("group scores reject encoded integers before checking rubric support", {
  d <- ga_data()
  class(d$Score) <- "uint32"
  expect_error(ga_pair(d), "Score outside")
})

test_that("far-tail posterior moments agree with a dense grid at high orders", {
  d <- expand.grid(Person = 1:2, Group = "X", Criterion = c("S", "G"), Rater = letters[1:2])
  d$Score <- 1
  theta <- seq(-30, 80, by = .025)
  ll <- 4 * plogis(theta - 80, log.p = TRUE) + dnorm(theta, sd = 3, log = TRUE)
  w <- exp(ll - max(ll))
  loglik <- 2 * (max(ll) + log(.025 * sum(w)))
  w <- w / sum(w)
  mu <- sum(w * theta)
  variance <- sum(w * (theta - mu)^2)
  for (q in 242:243) {
    out <- .mfrm_ga_fixed(d, list(S = 80, G = 80), c(a = 0, b = 0), "G", 0,
                          theta_sd = 3, quad_points = q, verify_quadrature = FALSE)
    expect_equal(out$logLik, loglik, tolerance = 1e-11)
    expect_equal(out$persons$theta, rep(mu, 2), tolerance = 1e-11)
    expect_equal(out$persons$theta_var, rep(variance, 2), tolerance = 1e-11)
  }
  # The posterior is centered near 36, outside the compact rule. Retrying
  # on the population scale must still pass the standard stability checks.
  checked <- .mfrm_ga_fixed(d, list(S = 80, G = 80), c(a = 0, b = 0), "G", 0, theta_sd = 3)
  expect_equal(checked$quadrature_check$theta_node_sd, 3)
  expect_true(is.na(checked$quadrature_check$joint_change))
  expect_lt(max(abs(c(checked$logLik - loglik, checked$persons$theta - mu,
                      checked$persons$theta_var - variance))), 1e-8)
  # Both 242 and 243 unit-scale rules miss the same tail of this tilted
  # normal. The four near-zero success probabilities tilt its mean by 4v.
  tilted <- .mfrm_ga_fixed(d, list(S = 800, G = 800), c(a = 0, b = 0), "G", 0,
                            theta_sd = 2.1)
  expect_lt(max(abs(tilted$persons$theta_var - 2.1^2)), 1e-8)
  expect_lt(max(abs(tilted$persons$theta - 4 * 2.1^2)), 1e-8)
  expect_equal(tilted$quadrature_check$theta_node_sd, 2.1)
})

test_that("a change in both quadrature axes can exceed both single-axis changes", {
  # Independently integrated on uniform grids with spacings 0.125 and 0.0625.
  # The earlier rule stopped at 63 x 31 for the split assignment and
  # 127 x 31 for the crossed assignment. Both exceeded 1e-8 in a variance.
  steps <- setNames(lapply(0:4, function(i) seq(-1.75, -.25, .5) + .5 * i), paste0("C", 1:5))
  d <- expand.grid(Criterion = names(steps), Person = c("a", "b"), Rater = c("x", "y"),
                   Group = "pair", stringsAsFactors = FALSE)
  check <- function(data, v, w, reference, q = 31L) {
    f <- .mfrm_ga_fixed(data, steps, c(x = -.5, y = .5), c("C4", "C5"), sqrt(w), sqrt(v),
                        quad_points = q)
    p <- f$persons
    value <- c(f$logLik, f$groups$eta, f$groups$eta_var, p$theta, p$theta_var,
               p$theta_eta_cov, p$phi, p$phi_var)
    expect_lt(max(abs(value - reference)), 1e-8)
    qc <- f$quadrature_check
    expect_equal(qc$theta_node_sd, 1)
    expect_true(all(c(qc$max_change, qc$joint_change) <= 1e-8))
    qc
  }
  split <- d[c(1:5, 16:20), ]
  split$Score <- c(3, 4, 4, 1, 2, 4, 0, 3, 1, 0)
  ref <- c(-16.384930101170642, -.558812679683273, .326124728472070, .619509464698051,
           .232306861118803, .353260302691300, .231762772909356, -.185507110296771,
           -.073565993607066, .060696785014778, -.326505818564471, .308370810569822,
           .410755514167289)
  checked <- check(split, 4.67, .78, ref)
  expect_true(all(checked$order > c(63, 31)))
  limit <- check(split, 4.67, .78, ref, 243L)
  expect_equal(unname(limit$comparison), c(242, 242))
  expect_true(is.finite(limit$range_change) && limit$range_change <= 1e-8)

  # The same score pattern in three independent pairs. At 63 x 31 each
  # log likelihood is within tolerance but the total misses by 1.19e-8.
  split$Score <- c(4, 3, 4, 2, 1, 4, 2, 4, 0, 2)
  pooled <- do.call(rbind, lapply(1:3, function(j) {
    transform(split, Group = j, Person = paste0(Person, j))
  }))
  many <- .mfrm_ga_fixed(pooled, steps, c(x = -.5, y = .5), c("C4", "C5"),
                         sqrt(.78), sqrt(4.67))
  expect_lt(abs(many$logLik - 3 * (-15.2818450509819)), 1e-8)
  expect_lt(max(abs(many$groups$logLik + 15.2818450509819)), 1e-8)

  # A uniform expansion makes the centre too coarse for these independent
  # repeats, even though the compact estimate agrees with direct integration.
  repeated <- d
  repeated$Rater <- ifelse(repeated$Person == "a", "x", "y")
  repeated$Score <- c(3, 3, 1, 2, 2, 1, 3, 1, 1, 0, 1, 2, 0, 3, 4, 2, 1, 3, 2, 4)
  narrow <- .mfrm_ga_fixed(repeated, steps, c(x = -.5, y = .5), c("C4", "C5"),
                           sqrt(.78), sqrt(4.67), repeated_ratings = "independent")
  expect_lt(narrow$quadrature_check$range_change, 1e-8)
  expect_equal(narrow$quadrature_check$theta_node_sd, 1)

  d$Score <- c(4, 4, 4, 4, 4, 2, 3, 1, 1, 1, 4, 3, 4, 3, 3, 2, 2, 1, 1, 0)
  check(d, 1, .5, c(-21.653574009546958, .250268219828330, .181050162120653,
        1.821616735670077, -.635527567869887, .231823714468987, .109561353611390,
        -.089209298840486, -.051889399140780, 2.071884955498386, -.385259348041557,
        .234455278908665, .186832717450483))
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

test_that("identifiers, shared activities and repeated ratings preserve the sampling units", {
  d <- ga_data()
  large <- rep(10^15 + 0:1, each = 2)
  expect_error(ga_pair(transform(d, Person = large)), "collapse")
  expect_error(ga_pair(transform(d, Group = large)), "collapse")
  expect_equal(nrow(ga_pair(transform(d, Person = sprintf("%.0f", large)))$persons), 2L)
  expect_equal(ga_pair(transform(d, Group = " pair ", Rater = paste0(Rater, " "))), ga_pair())
  expect_error(ga_pair(transform(d, Group = rep(c("pair", "pair "), each = 2))), "collapse")
  expect_error(ga_pair(transform(d, Activity = c(NA, "A", NA, "B"))), "one shared activity")
  expect_equal(ga_pair(transform(d, Activity = c(NA, "A", NA, "A"))), ga_pair())
  dup <- rbind(d, d[2, ])
  expect_error(ga_pair(dup), "Repeated rating")
  expect_error(ga_pair(transform(dup, Score = c(d$Score, 0))), "Repeated rating")
  fit <- function(x, ...) .mfrm_ga_fixed(x, list(S = c(-.7, .45), G = c(-.35, .8)),
                                         c(x = -.2, y = .2, z = -.2), "G", .7, ...)
  independent <- fit(dup, repeated_ratings = "independent")
  dup$Rater[5] <- "z"
  expect_equal(independent, fit(dup))
  expect_error(fit(d, verify_quadrature = NA), "verify_quadrature")
  expect_equal(fit(d, theta_sd = 1.2)$quadrature_check$order["eta"], c(eta = 31))
})

test_that("separate quadrature checks recover the likelihood ranking and posterior uncertainty", {
  g <- paste0("G", 1:4)
  criteria <- c(paste0("S", 1:4), g)
  steps <- setNames(rep(list(c(-1.5, -.5, .5, 1.5)), 8), criteria)
  d <- expand.grid(Person = 1:4, Group = "A", Criterion = criteria, Rater = c("x", "y"))
  d$Score <- ifelse(d$Criterion %in% g, 3, 2)
  fit <- function(sd, ...) .mfrm_ga_fixed(d, steps, c(x = -.2, y = .2), g, sd, ...)

  # Direct five-category probabilities on a uniform grid, independent of GH.
  z <- seq(-9, 9, by = .05)
  phi <- outer(z, z, "+")
  prob <- function(x, k) {
    exp(k * x + k * (4 - k) / 2) /
      (1 + exp(x + 1.5) + exp(2 * x + 2) + exp(3 * x + 1.5) + exp(4 * x))
  }
  one <- .05 * dnorm(z) * (prob(z - .2, 2) * prob(z + .2, 2) *
                             prob(phi - .2, 3) * prob(phi + .2, 3))^4
  ll <- vapply(c(1, 1.2), function(sd) {
    weights <- sweep(one, 2L, colSums(one)^3 * .05 * dnorm(z, sd = sd), "*")
    mass <- sum(weights)
    avg <- function(x) sum(weights * x) / mass
    variance <- function(x) avg((x - avg(x))^2)
    eta <- phi - z
    f <- fit(sd)
    expect_true(f$quadrature_check$stable && all(f$quadrature_check$order > 31))
    expect_lt(max(abs(c(f$logLik, f$groups$eta, f$groups$eta_var, unlist(f$persons[1, 3:7])) -
                      c(log(mass), avg(eta), variance(eta), avg(z), variance(z),
                        avg(z * eta) - avg(z) * avg(eta), avg(phi), variance(phi)))), 1e-8)
    f$logLik
  }, 0)
  expect_lt(ll[1], ll[2])
  expect_error(fit(2, quad_points = 243), "unstable")
  expect_equal(fit(0)$quadrature_check$order[["eta"]], 1)
})

test_that("unequal groups and incomplete crossing factor over groups", {
  a <- ga_data()
  b <- transform(a, Group = "trio", Person = paste0(Person, "2"))
  b <- rbind(b, transform(b[1:2, ], Person = "c"), transform(b[2, ], Rater = "y"))
  both <- ga_pair(rbind(a, b))
  expect_equal(both$logLik, ga_pair(a)$logLik + ga_pair(b)$logLik)
  expect_equal(both$persons$phi_var, c(ga_pair(a)$persons$phi_var, ga_pair(b)$persons$phi_var))
})

test_that("repeated member patterns retain every group contribution and derivative", {
  steps <- list(S = c(-.9, .3), T = c(-.9, .3), G = c(-.9, .3), H = c(-.9, .3))
  d <- expand.grid(Criterion = names(steps), Person = letters[1:6], stringsAsFactors = FALSE)
  d$Group <- ifelse(d$Person %in% letters[1:3], "first", "second")
  d$Rater <- "x"
  d$Score <- 1
  d$Score[d$Person %in% c("c", "f") & d$Criterion == "H"] <- 2
  d$Rater[d$Person == "f" & d$Criterion == "T"] <- "y"
  # Alternate the two loadings and separate members with identical records.
  mixed <- d[order(match(d$Person, c("a", "c", "b", "d", "f", "e")),
                   match(d$Criterion, c("T", "G", "S", "H"))), ]
  for (sd in c(0, .65)) {
    fit <- function(x) .mfrm_ga_fixed(x, steps, c(x = -.25, y = .4), c("G", "H"), sd,
                                      quad_points = 9L, verify_quadrature = FALSE,
                                      variance_score = TRUE)
    a <- fit(d)
    b <- fit(mixed)
    expect_equal(a$groups, b$groups, tolerance = 1e-12)
    expect_equal(a$variance_score, b$variance_score, tolerance = 1e-12)
    b_people <- b$persons[match(a$persons$Person, b$persons$Person), ]
    row.names(b_people) <- NULL
    expect_equal(a$persons, b_people, tolerance = 1e-12)
  }
})
