












































































simulate_mfrm_ratings <- function(eta, thresholds, rating_min = 0L, uniforms = NULL,
                                  rating_levels = NULL) {
  if (!is.numeric(eta) || is.object(eta) || !is.null(dim(eta)) || any(!is.finite(eta)))
    stop("Supply a finite numeric vector of linear predictors in eta.", call. = FALSE)
  n <- length(eta)
  per_row <- is.matrix(thresholds)
  if (!is.numeric(thresholds) || is.object(thresholds) ||
      (!is.null(dim(thresholds)) && !per_row) || any(!is.finite(thresholds)))
    stop("Supply finite numeric thresholds as a vector or matrix.", call. = FALSE)
  if (per_row && nrow(thresholds) != n)
    stop("Supply one threshold row per rating predictor.", call. = FALSE)
  k_max <- if (per_row) ncol(thresholds) else length(thresholds)
  if (k_max < 1L || k_max >= .Machine$integer.max)
    stop("Supply at least one step and a representable number of categories.", call. = FALSE)
  if (!is.null(rating_levels)) {
    rating_levels <- .mfrm_rating_scale(rating_levels, if (!missing(rating_min)) rating_min)
    if (length(rating_levels) != k_max + 1L)
      stop("Supply one more grade in rating_levels than the number of thresholds.", call. = FALSE)
    rating_min <- 0L
  }
  if (!is.numeric(rating_min) || is.object(rating_min) || !is.null(dim(rating_min)) ||
      length(rating_min) != 1L || !is.finite(rating_min) || rating_min != trunc(rating_min) ||
      rating_min < -.Machine$integer.max || rating_min > .Machine$integer.max - k_max)
    stop("rating_min and the highest score must be representable integers.", call. = FALSE)
  if (!is.null(uniforms) &&
      (!is.numeric(uniforms) || is.object(uniforms) || !is.null(dim(uniforms)) ||
       length(uniforms) != n || any(!is.finite(uniforms) | uniforms < 0 | uniforms > 1)))
    stop("Supply one value in [0, 1] per rating in uniforms.", call. = FALSE)

  eta <- as.double(eta)
  weights <- matrix(0, n, k_max + 1L)
  maximum <- numeric(n)
  # Form adjacent log odds before summation so a common shift cancels.
  value <- numeric(n)
  for (k in seq_len(k_max)) {
    step <- if (per_row) thresholds[, k] else thresholds[k]
    value <- value + (eta - step)
    if (any(!is.finite(value)))
      stop("The generating parameters are too large for finite category logits.", call. = FALSE)
    weights[, k + 1L] <- value
    maximum <- pmax.int(maximum, value)
  }
  for (k in seq_len(k_max + 1L)) weights[, k] <- exp(weights[, k] - maximum)
  if (is.null(uniforms)) uniforms <- stats::runif(n)
  # Use the upper category at an internal tie, as in the planning sampler.
  target <- uniforms * rowSums(weights)
  cumulative <- numeric(n)
  score <- rep.int(as.integer(rating_min), n)
  for (k in seq_len(k_max)) {
    cumulative <- cumulative + weights[, k]
    score <- score + (target >= cumulative)
  }
  # Finite logits give positive mass at both ends, even after numerical underflow.
  score[uniforms == 0] <- as.integer(rating_min)
  score[uniforms == 1] <- as.integer(rating_min + k_max)
  if (!is.null(rating_levels)) return(stats::setNames(rating_levels[score + 1L], names(score)))
  score
}
