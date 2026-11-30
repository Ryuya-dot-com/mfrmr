source("inst/validation/testlet-rsm/fit.R")
study_dir <- "inst/validation/testlet-rsm/essay-study"
cache_dir <- "validation-results/testlet-essay-medium-v1"
variance <- c(null = 0, low = .48/8.12, reference = 2.53/8.12)
facets <- c("Essay", "Rater", "Criterion")
cohort <- function(seed, v, prefix) {
  set.seed(seed)
  n <- 67L
  d <- expand.grid(person = seq_len(n), task = 1:3, rater = 1:2, criterion = 1:2)
  ability <- rnorm(n)
  effect <- matrix(rnorm(n*3L), n)
  eta <- ability[d$person] + sqrt(v)*effect[cbind(d$person, d$task)] -
    c(-.35, 0, .35)[d$task] - c(-.4, .4)[d$rater] - c(.17, -.17)[d$criterion]
  m1 <- exp(eta + .7)
  u <- runif(nrow(d))*(1 + m1 + exp(2*eta))
  id <- paste0(prefix, sprintf("%03d", seq_len(n)))
  ratings <- data.frame(Person = id[d$person], Essay = paste0("T", d$task),
    Rater = paste0("R", d$rater), Criterion = paste0("C", d$criterion),
    Score = as.integer(u > 1) + as.integer(u > 1 + m1))
  list(data = ratings, theta = setNames(ability, id))
}

# The likelihood ratio below is evaluated separately per person before averaging.
score <- function(f, all, past, theta, order) {
  rule <- statmod::gauss.quad.prob(order, "normal")
  full <- mfrm_testlet_evaluate(all, f$parameters, rule)
  prev <- mfrm_testlet_evaluate(past, f$parameters, rule)
  logp <- full$person_loglik - prev$person_loglik
  eap <- prev$moments[, 1] + f$population_mean
  stopifnot(all(is.finite(logp)), all(logp <= 1e-9), all(is.finite(theta[all$persons])))
  cbind(logp, square_error = (eap - theta[all$persons])^2, posterior_sd = prev$moments[, 2])
}

analyze <- function(train, all, past, theta, model, seed, condition,
                    fit_orders = c(31L, 61L, 121L), refine = TRUE) {
  row <- data.frame(condition, local_true = unname(variance[condition]), seed,
    test_seed = seed + 10000L, model, order = NA_integer_, converged = FALSE,
    ready = FALSE, pred_ok = FALSE, k = NA_integer_, ll = NA_real_, local_hat = NA_real_,
    rater_diff = NA_real_, pop_var = NA_real_, log_score = NA_real_, mse = NA_real_,
    mean_sd = NA_real_, grid_diff = NA_real_, reason = "")
  tryCatch({
    for (q in fit_orders) {
      row$order <- q
      f <- fit_testlet_rsm(train, "Person", "Score", "Essay", facets, 0:2,
        testlet_variance = if (model == "ordinary") 0 else NULL, quad_points = q, refine = refine)
      a <- f$checks
      row$converged <- a$Convergence == 0L
      row$ready <- a$NumericalReady && a$InformationPositive && !a$EstimatedPersonVarianceBoundary
      if (row$ready) break
    }
    if (!row$ready) {
      row$reason <- sprintf("status=%d, grad=%.4g, gridGrad=%.4g, gridLL=%.4g, info=%s, personZero=%s",
        a$Convergence, a$MaxProjectedGradient, a$GradientDifference, a$LogLikDifference,
        a$InformationPositive, a$EstimatedPersonVarianceBoundary)
      return(row)
    }
    row$ll <- f$loglik
    row$k <- length(f$parameters) - as.integer(model == "ordinary")
    row$rater_diff <- unname(diff(f$facets$Rater))
    row$local_hat <- f$testlet_variance
    row$pop_var <- f$person_variance
    q <- max(q, 61L)
    low <- score(f, all, past, theta, q)
    high <- score(f, all, past, theta, 2L*q + 1L)
    row$grid_diff <- max(abs(low-high))
    if (row$grid_diff > 1e-6 && q < 121L) {
      low <- score(f, all, past, theta, 121L)
      high <- score(f, all, past, theta, 243L)
      row$grid_diff <- max(abs(low-high))
    }
    row$pred_ok <- row$grid_diff <= 1e-6
    if (row$pred_ok) {
      row$log_score <- mean(high[, "logp"])
      row$mse <- mean(high[, "square_error"])
      row$mean_sd <- mean(high[, "posterior_sd"])
    } else row$reason <- "prediction_quadrature"
    row
  }, error = function(e) { row$reason <- conditionMessage(e); row })
}

prediction_design <- function(train, test) {
  prepare <- function(d) mfrm_testlet_data(d, "Person", "Score", "Essay", facets, 0:2)
  all <- prepare(test$data)
  stopifnot(nrow(train) == 804L, identical(prepare(train)$basis, all$basis),
            !any(train$Person %in% test$data$Person))
  past <- all
  past$cells <- lapply(all$cells, function(b) {
    stopifnot(identical(names(b), as.character(1:3)))
    b[1:2]
  })
  list(all = all, past = past)
}

job <- function(rep_id, condition) {
  path <- file.path(cache_dir, sprintf("%s-%03d.rds", condition, rep_id))
  if (file.exists(path)) return(invisible(NULL))
  seed <- 6800000L + rep_id
  train <- cohort(seed, variance[condition], "A")$data
  test <- cohort(seed + 10000L, variance[condition], "B")
  design <- prediction_design(train, test)
  all <- design$all
  past <- design$past
  rows <- do.call(rbind, lapply(c("ordinary", "testlet"), function(m)
    analyze(train, all, past, test$theta, m, seed, condition)))
  if (all(rows$ready)) stopifnot(diff(rows$ll) >= -1e-5, diff(rows$k) == 1L)
  if (rep_id == 1L && rows$ready[1]) {
    ref <- mfrmr::fit_mfrm(train, "Person", facets, "Score", rating_min = 0L, rating_max = 2L,
      control = list(quad_points = 81L, mml_integration = "fixed"))
    ll <- logLik(ref)
    stopifnot(ref$readiness$ready, abs(as.numeric(ll) - rows$ll[1]) < 1e-5,
              attr(ll, "df") == rows$k[1], attr(ll, "nobs") == 67L)
  }
  tmp <- tempfile(tmpdir = cache_dir)
  saveRDS(rows, tmp)
  stopifnot(file.rename(tmp, path))
  invisible(NULL)
}

if (sys.nframe() == 0L) {
  a <- as.integer(commandArgs(TRUE))
  stopifnot(length(a) == 3L, 1 <= a[1], a[1] <= a[2], a[2] <= 100, a[3] >= 1)
  dir.create(cache_dir, showWarnings = FALSE, recursive = TRUE)
  jobs <- expand.grid(condition = names(variance), id = seq.int(a[1], a[2]), stringsAsFactors = FALSE)
  results <- parallel::mclapply(seq_len(nrow(jobs)), function(i) job(jobs$id[i], jobs$condition[i]),
                                 mc.cores = a[3], mc.set.seed = FALSE)
  stopifnot(!any(vapply(results, inherits, logical(1), "try-error")))
}
