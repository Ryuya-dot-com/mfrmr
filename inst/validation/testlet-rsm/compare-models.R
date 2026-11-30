# Two complete RSM panels from the existing study. Fit on seed 1 and predict
# rater 2's entire block conditional on rater 1's ratings for people in seed 2.
source("inst/validation/testlet-rsm/fit.R")
source("inst/validation/rater-inference/rating-generators.R")
facets <- c("Rater", "Criterion")
make_input <- function(d) mfrm_testlet_data(d, "Person", "Score", "Rater", facets, 0:2)

predict_block <- function(fit, full, first, order) {
  rule <- statmod::gauss.quad.prob(order, dist = "normal")
  joint <- mfrm_testlet_evaluate(full, fit$parameters, rule)$person_loglik
  observed <- mfrm_testlet_evaluate(first, fit$parameters, rule)$person_loglik
  logprob <- joint - observed
  stopifnot(all(is.finite(logprob)), all(logprob <= 1e-10))
  logprob
}

compare <- function(sd) {
  training_seed <- 4200001L
  prediction_seed <- 4200002L
  training <- halo_ratings("RSM", "complete", sd, training_seed)
  prediction <- halo_ratings("RSM", "complete", sd, prediction_seed)
  # The same printed IDs denote new people in each independent dataset.
  prediction$Person <- paste0("new-", prediction$Person)
  train <- make_input(training)
  full <- make_input(prediction)
  stopifnot(identical(train$basis, full$basis),
            !length(intersect(train$persons, full$persons)),
            identical(sort(unique(prediction$Rater)), c("R1", "R2")),
            all(table(prediction$Person, prediction$Rater) == 3L))
  # Keep the calibration coordinates for both raters. Integrate only blocks
  # observed before prediction in the denominator of p(R2,R1) / p(R1).
  first <- full
  first$cells <- lapply(full$cells, function(blocks) {
    stopifnot(identical(names(blocks), c("1", "2")))
    blocks["1"]
  })
  fits <- lapply(list(0, NULL), function(v) {
    fit_testlet_rsm(training, "Person", "Score", "Rater", facets, 0:2,
                    testlet_variance = v, quad_points = 61L)
  })
  stopifnot(all(vapply(fits, function(f) f$checks$NumericalReady &&
                         f$checks$InformationPositive, logical(1))))
  n <- length(train$persons)
  loglik <- vapply(fits, function(f) f$loglik, numeric(1))
  k <- c(length(fits[[1]]$parameters) - 1L, length(fits[[2]]$parameters))
  ordinary <- mfrmr::fit_mfrm(training, "Person", facets, "Score", rating_min = 0L,
                              rating_max = 2L, control = list(quad_points = 61L,
                                                             mml_integration = "fixed"))
  ll0 <- logLik(ordinary)
  stopifnot(ordinary$readiness$ready, abs(loglik[1] - as.numeric(ll0)) < 1e-5,
            k[1] == attr(ll0, "df"), n == attr(ll0, "nobs"),
            k[2] == k[1] + 1L, diff(loglik) >= -1e-6)
  scores <- vapply(fits, predict_block, numeric(length(full$persons)),
                   full = full, first = first, order = 61L)
  higher <- vapply(fits, predict_block, numeric(length(full$persons)),
                   full = full, first = first, order = 123L)
  stopifnot(max(abs(scores - higher)) < 1e-6)
  gain <- higher[, 2] - higher[, 1]
  data.frame(local_sd = sd, training_seed, prediction_seed, n_train = n,
             n_predict = nrow(higher), local_variance_hat = fits[[2]]$testlet_variance,
             ordinary_loglik = loglik[1], testlet_loglik = loglik[2],
             ordinary_k = k[1], testlet_k = k[2],
             twice_loglik_gain = 2*diff(loglik), delta_AIC = diff(-2*loglik + 2*k),
             delta_BIC = diff(-2*loglik + log(n)*k),
             ordinary_mean_log_score = mean(higher[, 1]), testlet_mean_log_score = mean(higher[, 2]),
             mean_log_score_gain = mean(gain), paired_person_se = sd(gain)/sqrt(length(gain)),
             ordinary_rater_contrast = unname(diff(fits[[1]]$facets$Rater)),
             testlet_rater_contrast = unname(diff(fits[[2]]$facets$Rater)),
             ordinary_mean_person_sd = mean(fits[[1]]$person$ConditionalSD),
             testlet_mean_person_sd = mean(fits[[2]]$person$ConditionalSD))
}
result <- do.call(rbind, lapply(c(0, .8), compare))
print(result, row.names = FALSE, digits = 5)
write.csv(result, "inst/validation/testlet-rsm/model-comparison.csv", row.names = FALSE)
