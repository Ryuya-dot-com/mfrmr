# Run from the repository root. Pass a seed suffix (1..6) and a record length.
source("inst/validation/testlet-rsm/fit.R")
cache <- "validation-results/testlet-quadrature-pilot"

cohort <- function(seed, blocks) {
  set.seed(seed)
  ability <- rnorm(40L)
  ratings <- expand.grid(criterion = c("easier", "harder"), block = seq_len(30L),
                         person = sprintf("P%02d", seq_along(ability)),
                         stringsAsFactors = FALSE)
  shift <- rep(rnorm(40L * 30L, sd = 0.8), each = 2L)
  eta <- rep(ability, each = 60L) + shift - rep(c(-0.2, 0.2), nrow(ratings) / 2L)
  ratings$score <- as.integer(runif(nrow(ratings)) < plogis(eta))
  list(ratings = ratings[ratings$block <= blocks, ], ability = ability)
}

run_order <- function(seed, blocks, order, data, inner_order = order) {
  start <- proc.time()[["elapsed"]]
  fit <- tryCatch(fit_testlet_rsm(data$ratings, "person", "score", "block", "criterion",
                                  0:1, quad_points = order, refine = TRUE,
                                  inner_quad_points = inner_order), error = identity)
  elapsed <- proc.time()[["elapsed"]] - start
  trial <- data.frame(seed, blocks, nodes = order, elapsed, converged = FALSE, usable = FALSE,
                      reason = "", local_variance = NA_real_, person_variance = NA_real_,
                      local_zero = NA, person_zero = NA, contrast = NA_real_, contrast_se = NA_real_,
                      ll_gap = NA_real_, gradient_gap = NA_real_, moment_gap = NA_real_,
                      projected_gradient = NA_real_, min_eigenvalue = NA_real_)
  persons <- data.frame(seed, blocks, nodes = order, person = sort(unique(data$ratings$person)),
                        truth = data$ability, eap = NA_real_, conditional_sd = NA_real_,
                        coarse_eap = NA_real_, coarse_sd = NA_real_)
  if (inherits(fit, "error")) {
    trial$reason <- conditionMessage(fit)
    return(list(trial = trial, persons = persons))
  }
  ck <- fit$checks
  trial$converged <- ck$Convergence == 0L
  trial$usable <- ck$NumericalReady && ck$InformationPositive
  trial$local_zero <- ck$EstimatedVarianceBoundary
  trial$person_zero <- ck$EstimatedPersonVarianceBoundary
  trial$reason <- paste(c(if (!trial$converged) "optimizer", if (ck$SearchBoundary) "search_limit",
                          if (ck$LogLikDifference >= 1e-6) "loglik_grid",
                          if (ck$GradientDifference >= 1e-5) "gradient_grid",
                          if (ck$MomentDifference >= 1e-6) "moment_grid",
                          if (ck$MaxProjectedGradient >= 1e-5) "projected_gradient",
                          if (ck$NumericalReady && !ck$InformationPositive) "information"),
                        collapse = "+")
  trial$local_variance <- fit$testlet_variance
  trial$person_variance <- fit$person_variance
  trial$contrast <- unname(diff(fit$facets$criterion[c("easier", "harder")]))
  if (trial$usable && !trial$local_zero && !trial$person_zero)
    trial$contrast_se <- sqrt(2 * fit$covariance[1L, 1L])
  trial$ll_gap <- ck$LogLikDifference
  trial$gradient_gap <- ck$GradientDifference
  trial$moment_gap <- ck$MomentDifference
  trial$projected_gradient <- ck$MaxProjectedGradient
  trial$min_eigenvalue <- ck$MinInformationEigenvalue
  stopifnot(identical(persons$person, fit$person$Person))
  persons$eap <- fit$person$EAP
  persons$conditional_sd <- fit$person$ConditionalSD
  if (order == 31L) {
    input <- mfrm_testlet_data(data$ratings, "person", "score", "block", "criterion", 0:1)
    ev <- mfrm_testlet_evaluate(input, fit$parameters,
                                statmod::gauss.quad.prob(order, dist = "normal"))
    persons$coarse_eap <- ev$moments[, 1L] + fit$population_mean
    persons$coarse_sd <- ev$moments[, 2L]
  }
  list(trial = trial, persons = persons)
}

if (sys.nframe() == 0L) {
  args <- as.integer(commandArgs(TRUE))
  stopifnot(length(args) == 2L, args[1L] %in% 1:6, args[2L] %in% c(3L, 10L, 30L))
  seed <- 6910000L + args[1L]
  blocks <- args[2L]
  data <- cohort(seed, blocks)
  stopifnot(nrow(data$ratings) == 80L * blocks, all(table(data$ratings$person) == 2L * blocks))
  for (order in c(31L, 61L, 121L)) {
    file <- file.path(cache, sprintf("%d-%02d-%03d.rds", seed, blocks, order))
    if (file.exists(file)) {
      result <- readRDS(file)
    } else {
      result <- run_order(seed, blocks, order, data)
      dir.create(dirname(file), recursive = TRUE, showWarnings = FALSE)
      tmp <- tempfile(tmpdir = dirname(file))
      saveRDS(result, tmp)
      stopifnot(file.rename(tmp, file))
    }
    print(result$trial[c("seed", "blocks", "nodes", "elapsed", "usable", "reason")],
          row.names = FALSE)
    if (order >= 61L && result$trial$usable) break
  }
}
