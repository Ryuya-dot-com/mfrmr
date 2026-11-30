cells <- expand.grid(Rater = c("R1", "R2"), Criterion = paste0("C", 1:3),
                     stringsAsFactors = FALSE)
n <- 180L
severity <- c(R1 = -.4, R2 = .4)
difficulty <- c(C1 = -.5, C2 = .1, C3 = .4)
step_size <- list(RSM = c(.7, .7, .7), PCM = c(.45, .8, 1.15))

simulate_ratings <- function(model, panel, seed, mu = .4, sigma = 1.2) {
  set.seed(seed)
  theta <- rnorm(n, mean = mu, sd = sigma)
  cell_rows <- rep(seq_len(nrow(cells)), each = n)
  d <- data.frame(Person = rep(seq_len(n), nrow(cells)), cells[cell_rows, ], row.names = NULL)
  eta <- theta[d$Person] - severity[d$Rater] - difficulty[d$Criterion]
  a <- step_size[[model]][match(d$Criterion, paste0("C", 1:3))]
  mass1 <- exp(eta + a)
  denom <- 1 + mass1 + exp(2 * eta)
  u <- runif(nrow(d))
  d$Score <- (u > 1 / denom) + (u > (1 + mass1) / denom)
  if (panel == "linked") {
    # 36 shared persons, 72 unique to each rater. Everyone receives three criteria.
    d <- d[d$Person %% 5L == 0L | d$Rater == ifelse(d$Person %% 2L == 0L, "R1", "R2"), ]
  }
  d
}
