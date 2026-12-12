# Fixed RSM, 4 criteria. Compare omitting R04 on paired two- and four-rater plans.
# Five fixed abilities x 20,000 independent people. Worst-case pointwise MCSE 0.354 pp.
# Require exact agreement on decisions and check simulated change rates within 5 MCSE
# of independent convolution, using the exact variance under the model.
library(mfrmr)
out <- commandArgs(TRUE)[1]
dir.create(out, recursive = TRUE, showWarnings = FALSE)
d <- load_mfrmr_data("example_core")
f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
stopifnot(f$readiness$ready)
b <- mfrm_calibration_bundle(f, "pilot-v1")
cat(R.version.string, "mfrmr", as.character(packageVersion("mfrmr")), b$sha256, "\n")
all_cells <- unique(d[c("Rater", "Criterion")])
short <- all_cells$Rater %in% c("R01","R04")
lost <- all_cells$Rater == "R04"
plans <- list(two = short, four = rep(TRUE, nrow(all_cells)))
stopifnot(nrow(all_cells) == 16L, sum(lost) == 4L, sum(short) == 8L)
grid <- c(-1,-.25,0,.25,1)
# Under this Rasch rating scale the WLE score equation depends on the sum.
# Evaluate its sign at the operational cut directly from the first three moments.
cut <- function(cells) {
  loc <- function(facet) {
    v <- subset(f$facets, Facet == facet)
    v$Estimate[match(cells[[facet]],v$Level)]
  }
  eta <- -loc("Rater") - loc("Criterion")
  moments <- vapply(eta, function(z) {
    p <- exp(c(0,cumsum(z - f$steps$Estimate)))
    p <- p / sum(p)
    m <- sum(0:3*p)
    c(m, sum((0:3-m)^2*p), sum((0:3-m)^3*p))
  }, numeric(3))
  m <- rowSums(moments)
  unname(ceiling(m[1] - m[3]/(2*m[2])))
}
# Retained and omitted sums are independent at fixed theta.
pmf <- function(rows) {
  z <- classification_table(f, all_cells[rows, ], theta = grid)$scores
  matrix(z$Probability, nrow = 1L + 3L*sum(rows))
}
omitted <- pmf(lost)
exact <- do.call(rbind, lapply(names(plans), function(id) {
  use <- plans[[id]]
  other <- use & !lost
  retained <- pmf(other)
  threshold <- cut(all_cells[use, ])
  after <- cut(all_cells[other, ])
  pair <- expand.grid(s = 0:(3*sum(other)), r = 0:12)
  full_pass <- pair$s + pair$r >= threshold
  rest_pass <- pair$s >= after
  info <- compute_information(f, c(-1,1), 9, rating_plan = transform(all_cells[use, ], Count = 1L), by = "Rater")
  se <- subset(info$level_information, Level == "R04" & Theta %in% grid)
  do.call(rbind, lapply(seq_along(grid),function(k) {
    mass <- as.vector(outer(retained[,k],omitted[,k]))
    stopifnot(abs(sum(mass) - 1) < 1e-12)
    data.frame(plan=id,theta=grid[k],threshold=threshold,after=after,
      se=info$test_information$SE[info$test_information$Theta == grid[k]],se_after=se$SEWithout[k],
      exact=sum(mass[full_pass != rest_pass]),
      correct_to_wrong=sum(mass[full_pass == (grid[k]>=0) & full_pass != rest_pass]),
      wrong_to_correct=sum(mass[full_pass != (grid[k]>=0) & full_pass != rest_pass]))
  }))
}))
rownames(exact) <- NULL
seed <- 4264000L
size <- 5000L
file <- function(i) file.path(out, sprintf("paired-%02d.rds", i))
for (i in 1:20) {
  if (file.exists(file(i))) next
  people <- sprintf("S%05d",1:size)
  theta <- rep(grid, each = size/length(grid))
  nd <- all_cells[rep(seq_len(nrow(all_cells)), each = size), ]
  nd$Person <- rep(people, times = nrow(all_cells))
  nd$Score <- simulate(f, nsim = 1L, newdata = nd, theta = rep(theta, nrow(all_cells)), seed = seed+i)[[1]]
  z <- data.frame(block=i, seed=seed+i, person=people, theta=theta)
  for (id in names(plans)) {
    use <- rep(plans[[id]], each = size)
    x <- score_mfrm_bundle(b, nd[use, ], leave_one_out = "Rater", cut_scores = 0)
    h <- subset(x$influence, Level == "R04")
    stopifnot(identical(h$Person, people), all(h$Comparable))
    row <- exact[exact$plan == id, ][1, ]
    passed <- function(keep, cutoff) rowSums(matrix(nd$Score[keep]-1, nrow=size)) >= cutoff
    pre <- passed(use,row$threshold)
    post <- passed(use & nd$Rater != "R04",row$after)
    stopifnot(all(pre == (h$BaselineCategory == 2)), all(post == (h$Category == 2)),
              all(h$DecisionChanged == (pre != post)))
    z[[id]] <- h$DecisionChanged
    z[[paste0(id,"_baseline")]] <- h$BaselineEstimate
    z[[paste0(id,"_reduced")]] <- h$Estimate
  }
  saveRDS(list(calibration=b$sha256, exact=exact, result=z),file(i))
  cat("block",i,"complete\n")
}
raw <- do.call(rbind,lapply(1:20, function(i) {
  obj <- readRDS(file(i))
  stopifnot(identical(obj$calibration,b$sha256), identical(obj$exact,exact),
            all(obj$result$seed == seed+i), nrow(obj$result) == size)
  obj$result
}))
exact$n <- as.vector(table(raw$theta))[match(exact$theta, grid)]
exact$changed <- vapply(seq_len(nrow(exact)), function(i) {
  sum(raw[[exact$plan[i]]][raw$theta == exact$theta[i]])
},integer(1))
exact$rate <- exact$changed/exact$n
exact$mcse <- sqrt(exact$exact*(1-exact$exact)/exact$n)
exact$z <- (exact$rate-exact$exact)/exact$mcse
print(exact, digits=5)
paired <- do.call(rbind,lapply(grid, function(th) {
  x <- subset(raw, theta == th)
  diff <- x$four - x$two
  data.frame(theta=th, n=nrow(x), diff=mean(diff), mcse=sd(diff)/sqrt(nrow(x)))
}))
print(paired)
write.csv(exact,file.path(out,"changes.csv"),row.names=FALSE)
write.csv(paired,file.path(out,"paired.csv"),row.names=FALSE)
stopifnot(all(exact$n == 20000), all(abs(exact$z) < 5))
