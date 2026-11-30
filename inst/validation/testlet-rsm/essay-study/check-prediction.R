# Enumerate all 81 possible third-essay score patterns for the same history.
source("inst/validation/testlet-rsm/essay-study/simulate.R")
train <- cohort(6800001L, variance["reference"], "A")$data
one <- subset(train, Person == "A001")
patterns <- as.matrix(expand.grid(rep(list(0:2), 4L)))
new_ids <- sprintf("B%03d", seq_len(nrow(patterns)))
test <- do.call(rbind, lapply(seq_len(nrow(patterns)), function(i) {
  d <- one
  d$Person <- new_ids[i]
  d$Score[d$Essay == "T3"] <- unname(patterns[i, ])
  d
}))
design <- prediction_design(train, list(data = test))
truth <- setNames(rep(0, length(new_ids)), new_ids)
for (v in c(0, variance["reference"])) {
  nb <- ncol(design$all$design_X)
  f <- list(population_mean = .2, parameters = c(rep(.15, nb), -.9, .5, v, 1.2))
  s <- score(f, design$all, design$past, truth, 61L)
  stopifnot(max(s[, "posterior_sd"])-min(s[, "posterior_sd"]) < 1e-12,
            max(s[, "square_error"])-min(s[, "square_error"]) < 1e-12,
            abs(sum(exp(s[, "logp"]))-1) < 1e-10)
  cat("local variance", v, "sum of conditional probabilities", format(sum(exp(s[, "logp"])), digits = 15), "\n")
}
