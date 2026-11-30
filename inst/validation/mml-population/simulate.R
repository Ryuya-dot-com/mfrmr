# From the repository root, with mfrmr 0.3.3 and TAM installed:
# Rscript inst/validation/mml-population/simulate.R [replications_per_condition] [workers] [output_dir] [patched|archive]
# With archive, reproduce the revised model on the original ZIP using ~ 1.
suppressPackageStartupMessages(library(mfrmr))
stopifnot(requireNamespace("TAM", quietly = TRUE), packageVersion("mfrmr") >= "0.3.3")
argv <- commandArgs(trailingOnly = TRUE)
reps <- if (length(argv)) as.integer(argv[1]) else 50L
workers <- if (length(argv) >= 2L) as.integer(argv[2]) else 1L
out <- if (length(argv) >= 3L) argv[3] else "validation-results/mml-population"
version_mode <- if (length(argv) >= 4L) match.arg(argv[4], c("patched", "archive")) else "patched"
stopifnot(reps > 0, workers > 0)
dir.create(out, recursive = TRUE, showWarnings = FALSE)
conditions <- data.frame(mu = c(0, .7, 0, 0, .7), sigma = c(1, 1, .6, 1.5, 1.5))
grid <- expand.grid(rep = seq_len(reps), condition = seq_len(nrow(conditions)),
                    model = c("RSM", "PCM"), stringsAsFactors = FALSE)
n <- 240L
severity <- c(R1 = -.4, R2 = .4)
difficulty <- c(C1 = -.6, C2 = .05, C3 = .55)
ratings <- expand.grid(Person = seq_len(n), Rater = names(severity), Criterion = names(difficulty))
cells <- expand.grid(Rater = names(severity), Criterion = names(difficulty))
ids <- seq_len(n * length(severity))
item_ids <- with(cells, paste0(Criterion, "-Rater", Rater))

simulate_one <- function(i) {
  job <- grid[i, ]
  row <- conditions[job$condition, ]
  seed <- 283001L + (match(job$model, c("RSM", "PCM")) - 1L) * 1000000L +
    job$condition * 10000L + job$rep
  set.seed(seed)
  theta <- rnorm(n, row$mu, row$sigma)
  steps <- if (job$model == "RSM") matrix(rep(c(-.9, .1, .8), each = 3), nrow = 3) else
    rbind(c(-1.4, .1, 1.3), c(-.8, -.2, 1), c(-.5, .2, .3))
  truth <- steps[as.integer(cells$Criterion), , drop = FALSE] +
    difficulty[cells$Criterion] + severity[cells$Rater] - row$mu
  dat <- ratings
  eta <- theta[dat$Person] - severity[dat$Rater] - difficulty[dat$Criterion]
  adjacent <- eta - steps[as.integer(dat$Criterion), ]
  mass <- exp(cbind(0, adjacent[, 1], rowSums(adjacent[, 1:2]), rowSums(adjacent)))
  cum <- t(apply(mass / rowSums(mass), 1, cumsum))
  dat$Score <- rowSums(runif(nrow(dat)) > cum[, 1:3])
  wide <- matrix(dat$Score, ncol = 3, dimnames = list(NULL, names(difficulty)))
  fml <- if (job$model == "RSM") ~ item + step + Rater else ~ item + item:step + Rater
  controls <- list(nodes = seq(-12, 12, .2), conv = 1e-7, convD = 1e-7, maxiter = 1000)
  free_ref <- TAM::tam.mml.mfr(wide, facets = dat[ids, "Rater", drop = FALSE], pid = dat$Person[ids],
    formulaA = fml, constraint = "cases", verbose = FALSE,
    control = controls)
  # In TAM's case-centered coordinates, fixing the sum of criterion locations
  # to zero also fixes the overall threshold location (the old mfrmr model).
  A <- free_ref$A
  cols <- match(names(difficulty), dimnames(A)[[3]])
  stopifnot(!anyNA(cols))
  last <- tail(cols, 1)
  for (j in head(cols, -1)) A[, , j] <- A[, , j] - A[, , last]
  A <- A[, , -last, drop = FALSE]
  fixed_ref <- TAM::tam.mml(free_ref$resp, A = A, B = free_ref$B, pid = free_ref$person$pid,
    constraint = "cases", variance.fixed = matrix(c(1, 1, 1), 1), verbose = FALSE,
    control = c(controls, list(fac.oldxsi = .5)))
  references <- list(fixed = fixed_ref, estimated = free_ref)
  targets <- lapply(references, function(ref) {
    idx <- match(item_ids, ref$item$item)
    stopifnot(!anyNA(idx))
    cumulative <- as.matrix(ref$item[idx, paste0("AXsi_.Cat", 1:3)])
    tam_threshold <- cumulative - cbind(0, cumulative[, 1:2])
    tam_mu <- -mean(tam_threshold)
    tam_eap <- ref$person$EAP[match(seq_len(n), ref$person$pid)]
    stopifnot(all(is.finite(c(tam_threshold, tam_eap, ref$variance, ref$deviance))))
    list(mu = tam_mu, variance = ref$variance[1], loglik = -ref$deviance/2,
         threshold = tam_threshold, eap = tam_eap)
  })
  # Retain one shifted-population case per family for the offline regression tests.
  if (job$condition == 5L && job$rep == 1L) {
    stopifnot(free_ref$iter < controls$maxiter, fixed_ref$iter < controls$maxiter)
    fixture <- list(model = job$model, seed = seed, ratings = dat, cells = cells,
                    person = seq_len(n), tam_version = utils::packageDescription("TAM")$Version,
                    targets = targets)
    saveRDS(fixture, file.path(out, paste0("tam-population-", job$model, ".rds")), version = 2)
  }
  fit_args <- list(data = dat, person = "Person", facets = c("Rater", "Criterion"),
                   score = "Score", model = job$model, method = "MML", rating_min = 0, rating_max = 3)
  # This comparison deliberately fixes the reference distribution in every replicate.
  fixed_fit <- withCallingHandlers(do.call(fit_mfrm, c(fit_args, list(population_sd = 1))),
    mfrm_fixed_population_warning = function(w) invokeRestart("muffleWarning"))
  estimates <- list(fixed = fixed_fit,
                    estimated = do.call(fit_mfrm, if (version_mode == "patched") fit_args else
                      c(fit_args, list(population_formula = ~ 1))))
  stopifnot(estimates$estimated$population$mode == "estimated", estimates$fixed$population$mode == "fixed")
  do.call(rbind, lapply(names(estimates), function(setting) {
    ref <- references[[setting]]
    reference <- targets[[setting]]
    tam_threshold <- reference$threshold
    tam_mu <- reference$mu
    tam_eap <- reference$eap
    fit <- estimates[[setting]]
    mu <- if (setting == "fixed") 0 else unname(fit$population$coefficients["(Intercept)"])
    fac <- split(fit$facets, fit$facets$Facet)
    effects <- function(f, ids) f$Estimate[match(ids, f$Level)]
    locations <- effects(fac$Rater, cells$Rater) + effects(fac$Criterion, cells$Criterion)
    ladders <- do.call(rbind, lapply(as.character(cells$Criterion), function(criterion) {
      st <- if (job$model == "RSM") fit$steps else subset(fit$steps, ScaleLevel == criterion)
      st$Estimate[order(st$StepIndex)]
    }))
    threshold <- locations + ladders - mu
    eap <- fit$person$EAP[match(seq_len(n), fit$person$Person)]
    v <- fit$population$variance
    metrics <- c(mu_diff = abs(mu - tam_mu), var_diff = abs(v - ref$variance[1]),
                 threshold_diff = max(abs(threshold - tam_threshold)),
                 eap_diff = max(abs((eap - mu) - tam_eap)),
                 ll_diff = abs(fit$loglik + ref$deviance/2))
    stopifnot(all(is.finite(c(metrics, threshold, mu, v, eap))))
    data.frame(job, seed = seed, mu = row$mu, variance = row$sigma^2, setting, mu_hat = mu,
      variance_hat = v, tam_mu = tam_mu, tam_variance = ref$variance[1],
      threshold_mse = mean((threshold - truth)^2), person_mse = mean((eap - theta)^2),
      loglik = fit$loglik, tam_loglik = -ref$deviance/2, as.list(metrics),
      ready = isTRUE(fit$summary$InferenceReady), converged = isTRUE(fit$summary$Converged),
      quad_stable = isTRUE(fit$quadrature_check$stable), tam_iter = ref$iter,
      agree = all(metrics <= .01) && isTRUE(fit$summary$InferenceReady) && ref$iter < 1000)
  }))
}
# Every requested replication must be present. An error aborts before reporting a rate.
pieces <- parallel::mclapply(seq_len(nrow(grid)), simulate_one, mc.cores = workers, mc.set.seed = FALSE)
stopifnot(all(vapply(pieces, is.data.frame, logical(1))))
raw <- do.call(rbind, pieces)
stopifnot(nrow(raw) == 2 * nrow(grid))
write.csv(raw, file.path(out, "replications.csv"), row.names = FALSE)
summary_rows <- lapply(split(raw, list(raw$model, raw$condition, raw$setting), drop = TRUE), function(d) {
  delta <- d$variance_hat - d$variance
  data.frame(d[1, c("model", "mu", "variance", "setting")], reps = nrow(d),
    converged = sum(d$converged), ready = sum(d$ready), tam_below_maxiter = sum(d$tam_iter < 1000),
    agree = sum(d$agree), mean_hat = mean(d$mu_hat), mean_bias = mean(d$mu_hat - d$mu),
    variance_hat = mean(d$variance_hat), variance_bias = mean(delta),
    variance_bias_mcse = sd(delta)/sqrt(length(delta)), variance_rmse = sqrt(mean(delta^2)),
    threshold_rmse = sqrt(mean(d$threshold_mse)), person_rmse = sqrt(mean(d$person_mse)),
    max_threshold_diff = max(d$threshold_diff), max_eap_diff = max(d$eap_diff),
    max_var_diff = max(d$var_diff), max_ll_diff = max(d$ll_diff))
})
write.csv(do.call(rbind, summary_rows), file.path(out, "summary.csv"), row.names = FALSE)
writeLines(c(trimws(capture.output(sessionInfo()), which = "right"), paste("TAM", packageVersion("TAM")), paste("Calibration", version_mode)), file.path(out, "session.txt"))
