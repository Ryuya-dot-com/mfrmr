# Run from the package root. Keep every calibration fixed across implementations.
library(mfrmr)
cat("mfrmr", as.character(packageVersion("mfrmr")), "mirt", as.character(packageVersion("mirt")), "\n")
cases <- readRDS("tests/testthat/fixtures/item-only.rds")$cases
theta <- seq(-4, 4, .1)
for (model in names(cases)) {
  X <- cases[[model]]$X
  items <- colnames(X)
  d <- expand.grid(Person = rownames(X), Item = items, stringsAsFactors = FALSE)
  d$Score <- c(X)
  family <- switch(model, Rasch = "RSM", "2PL" = "GPCM", model)
  free <- family == "GPCM"
  f <- fit_mfrm(d, "Person", "Item", "Score", model = family, method = "MML",
    step_facet = if (family != "RSM") "Item", slope_facet = if (free) "Item",
    population_sd = if (free) 1,
    spec = if (free) list(noncenter_facet = "Item", gpcm_mml_identification = "unconstrained_slopes"))
  info <- compute_information(f, range(theta), length(theta), by = "Item")
  a <- if (free) f$slopes$Estimate else rep(1, length(items))
  b <- f$facets$Estimate
  stopifnot(identical(f$facets$Level, items), !free || identical(f$slopes$Level, items))
  type <- if (max(X) == 1) "2PL" else "gpcm"
  pars <- mirt::mirt(X, 1, itemtype = type, pars = "values")
  pars$est <- FALSE
  pars$value[pars$name == "a1"] <- a
  for (i in seq_along(items)) {
    step <- if (family == "RSM") f$steps$Estimate else
      f$steps$Estimate[f$steps$ScaleLevel == items[i]]
    idx <- pars$item == items[i] & grepl("^d([1-3])?$", pars$name)
    stopifnot(sum(idx) == length(step))
    pars$value[idx] <- -a[i] * cumsum(b[i] + step)
  }
  ref <- mirt::mirt(X, 1, itemtype = type, pars = pars, verbose = FALSE)
  test <- mirt::testinfo(ref, matrix(theta))
  gaps <- vapply(seq_along(items), function(i) {
    obj <- mirt::extract.item(ref, i)
    pr <- mirt::probtrace(obj, matrix(theta))
    sub <- info$level_information[info$level_information$Level == items[i], ]
    prob <- info$level_curves$Probability[info$level_curves$Level == items[i]]
    reduced <- mirt::testinfo(ref, matrix(theta), which.items = seq_along(items)[-i])
    c(probability = max(abs(c(pr) - prob)),
      information = max(abs(mirt::iteminfo(obj, matrix(theta)) - sub$Information)),
      SEWithout = max(abs(1/sqrt(reduced) - sub$SEWithout)))
  }, numeric(3))
  dif <- c(apply(gaps, 1, max), test = max(abs(test - info$test_information$Information)))
  print(data.frame(model, as.list(dif)))
  stopifnot(max(dif) < 1e-9)
  if (type != "2PL") next

  # Solve the WLE score independently for all 256 response patterns, including both extremes.
  pat <- as.matrix(expand.grid(rep(list(0:1), length(items))))
  people <- sprintf("P%03d", seq_len(nrow(pat)))
  wave <- expand.grid(Person = people, Item = items, stringsAsFactors = FALSE)
  wave$Score <- c(pat)
  batch <- score_mfrm_bundle(mfrm_calibration_bundle(f, model), wave, "Item", c(-.5, 0, .5))
  stopifnot(all(batch$influence$Comparable))
  gaps <- vapply(0:length(items), function(drop) {
    take <- seq_along(items) != drop
    disc <- a[take]
    loc <- b[take]
    result <- if (!drop) batch$scores else subset(batch$influence, Level == items[drop])
    stopifnot(identical(result$Person, people))
    expected <- vapply(as.vector(pat[, take] %*% disc), function(score) {
      eq <- function(t) {
        p <- plogis(disc * (t-loc))
        w <- disc^2 * p * (1-p)
        score - sum(disc * p) + .5 * sum(disc * w * (1 - 2*p)) / sum(w)
      }
      t <- uniroot(eq, c(-10, 10), tol = 1e-12)$root
      p <- plogis(disc * (t-loc))
      c(t, 1/sqrt(sum(disc^2*p*(1-p))))
    }, numeric(2))
    stopifnot(all(result$Category == 1L + findInterval(expected[1, ], c(-.5, 0, .5))))
    c(WLE = max(abs(result$Estimate - expected[1, ])), SE = max(abs(result$SE - expected[2, ])))
  }, numeric(2))
  print(data.frame(model, scores = nrow(pat)*ncol(gaps), as.list(apply(gaps, 1, max))))
  stopifnot(max(gaps) < 1e-8)
}
