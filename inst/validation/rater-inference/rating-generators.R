halo_ratings <- function(model, panel, sd, seed) {
  set.seed(seed)
  n <- 180L
  d <- expand.grid(Person = seq_len(n), r = 1:2, c = 1:3)
  theta <- rnorm(n, .4, 1.2)
  halo <- rnorm(2L * n)
  eta <- theta[d$Person] - c(-.4, .4)[d$r] - c(-.5, .1, .4)[d$c] +
    sd * halo[(d$r - 1L) * n + d$Person]
  a <- if (model == "RSM") .7 else c(.45, .8, 1.15)[d$c]
  mass1 <- exp(eta + a)
  draw <- runif(nrow(d)) * (1 + mass1 + exp(2 * eta))
  d$Score <- (draw > 1) + (draw > 1 + mass1)
  if (panel == "weak") {
    # In each block of 20 persons the first two link the raters.
    d <- d[(d$Person - 1L) %% 20L < 2L | d$r == 1L + d$Person %% 2L, ]
  }
  data.frame(Person = d$Person, Rater = paste0("R", d$r),
             Criterion = paste0("C", d$c), Score = d$Score)
}

bias_ratings <- function(per_cell, effect, seed) {
  set.seed(seed)
  n <- 4L * per_cell
  d <- expand.grid(Person = seq_len(n), assignment = 0:1, c = 1:5)
  r <- 1L + (d$Person - 1L + d$assignment) %% 8L
  eta <- rnorm(n)[d$Person] - seq(-.4, .4, length.out = 8L)[r] -
    seq(-.3, .3, length.out = 5L)[d$c] - effect * (r == 4L & d$c == 3L)
  cumulative_steps <- cumsum(c(0, -1.3, -.4, .4, 1.3))
  mass <- exp(sweep(outer(eta, 0:4), 2L, cumulative_steps, "-"))
  draw <- runif(nrow(d)) * rowSums(mass)
  score <- integer(nrow(d))
  cumulative <- 0
  for (k in 1:4) {
    cumulative <- cumulative + mass[, k]
    score <- score + (draw > cumulative)
  }
  data.frame(Person = d$Person, Rater = paste0("R", r),
             Criterion = paste0("C", d$c), Score = score)
}
