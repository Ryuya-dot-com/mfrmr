# Rscript inst/validation/halo-intervals/simulate.R 100 /path/to/results
library(mfrmr)
args <- commandArgs(TRUE)
if (length(args) != 2L) stop("Supply the replicate count and output directory.")
B <- as.integer(args[1L])
stopifnot(length(B) == 1L, is.finite(B), B >= 2L)
dir.create(args[2L], recursive = TRUE, showWarnings = FALSE)
outfile <- function(name) file.path(args[2L], name)

N <- 96L
d <- expand.grid(Person = seq_len(N), Rater = 1:6, Criterion = 1:3)
d <- subset(d, (Person + Rater) %% 3L != 0L)
severity <- seq(-.6, .6, length.out = 6L)
difficulty <- c(-.2, 0, .2)
truth <- severity[2] - severity[1]
pairs <- (d$Rater - 1L) * N + d$Person
design_eta <- -severity[d$Rater] - difficulty[d$Criterion]
d$Rater <- paste0("R", d$Rater)
d$Criterion <- paste0("C", d$Criterion)

# Within a replicate, all SDs share abilities, standard normal panel effects,
# and uniform response draws. Each rater grades all three assigned criteria.
one <- function(i) {
  seed <- 314159L + i
  set.seed(seed)
  theta <- rnorm(N, .4, 1.35)
  halo <- rnorm(N * 6L)
  u <- runif(nrow(d))
  lapply(c(0, .4, .8), function(s) {
    eta <- theta[d$Person] + design_eta + s * halo[pairs]
    m1 <- exp(eta + .6)
    norm <- 1 + m1 + exp(2 * eta)
    d$Score <- (u > 1 / norm) + (u > (1 + m1) / norm)
    result <- data.frame(Replicate = i, Seed = seed, HaloSD = s, Ready = FALSE,
      Status = "error", Estimate = NA_real_, ModelSE = NA_real_, SandwichSE = NA_real_)
    tryCatch({
      f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
      r <- subset(f$facets, Facet == "Rater")
      ix <- match(c("R1", "R2"), r$Level)
      est <- diff(r$Estimate[ix])
      se <- function(type) {
        V <- vcov(f, facet = "Rater", se_type = type)[ix, ix]
        sqrt(drop(crossprod(c(-1, 1), V %*% c(-1, 1))))
      }
      audit <- f$readiness
      result$Estimate <- est
      result$Ready <- isTRUE(audit$ready)
      result$Status <- paste(c(audit$status, audit$reason_codes), collapse = " ")
      if (result$Ready) {
        result$ModelSE <- se("model")
        result$SandwichSE <- se("sandwich")
      }
      result
    }, error = function(e) {
      result$Status <- conditionMessage(e)
      result
    })
  })
}

runs <- do.call(rbind, unlist(lapply(seq_len(B), one), recursive = FALSE))
write.csv(runs, outfile("replications.csv"), row.names = FALSE)
summary_rows <- lapply(split(runs, runs$HaloSD), function(x) {
  do.call(rbind, lapply(c("ModelSE", "SandwichSE"), function(type) {
    ok <- x$Ready & is.finite(x[[type]]) & x[[type]] > 0 & is.finite(x$Estimate)
    e <- x$Estimate[ok]
    se <- x[[type]][ok]
    covered <- abs(e - truth) <= qnorm(.975) * se
    rate <- mean(covered)
    ci <- if (length(e)) binom.test(sum(covered), length(e))$conf.int else c(NA, NA)
    data.frame(HaloSD = x$HaloSD[1], SE = type, Attempts = nrow(x), Ready = sum(x$Ready),
      Available = length(e), Truth = truth, Bias = mean(e - truth), EmpiricalSD = sd(e),
      MeanSE = mean(se), MeanWidth = 2 * qnorm(.975) * mean(se), Coverage = rate,
      MCSE = sqrt(rate * (1 - rate) / length(e)), MCLower = ci[1], MCUpper = ci[2])
  }))
})
write.csv(do.call(rbind, summary_rows), outfile("coverage.csv"), row.names = FALSE)
writeLines(trimws(capture.output(sessionInfo()), which = "right"), outfile("session.txt"))
