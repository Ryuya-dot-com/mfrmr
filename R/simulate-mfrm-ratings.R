#' Generate ratings from known predictors and step thresholds
#'
#' Draw one score per planned rating under a rating scale model (RSM) or
#' partial credit model (PCM). Use this when you know the generating values.
#' For an existing calibration, use \code{simulate(fit)}.
#'
#' @param eta Finite numeric vector of linear predictors in logits, one per
#'   rating. For example, subtract rater severity and criterion difficulty
#'   from ability. Reuse a person's ability across that person's ratings
#'   when the design assumes stable ability.
#' @param thresholds Finite step thresholds in logits. Supply a vector of
#'   K shared steps or a matrix with one row per rating and K columns.
#'   Put steps in category order, even if their values decrease. Use at
#'   least one step. Rows are matched by position.
#' @param rating_min Integer giving the lowest allowed score. All rows use
#'   the same K + 1 consecutive integer scores.
#' @param uniforms Optional numeric values from 0 to 1 inclusive, one per rating
#'   in row order. Supply the same values for matched ratings when comparing
#'   scenarios. By default the function draws one uniform per row using
#'   the current R random-number stream. Supplying values consumes no draws.
#'
#' @return An integer vector in input order, from \code{rating_min} through
#'   \code{rating_min + K}. Names on supplied uniforms are retained.
#' @details The log odds of category k versus k - 1 equal the predictor
#'   minus step k, counting from zero before adding \code{rating_min}.
#'   Higher severity therefore lowers expected scores. The sampler uses
#'   the upper category at an exact cumulative boundary, preserving the
#'   convention for planning simulations. The fitted-model method
#'   \code{simulate(fit)} uses the lower category at an exact tie.
#' @examples
#' # One performance, two raters. Hold the random draw fixed to isolate severity.
#' eta <- 0.5 - c(0, 1)
#' simulate_mfrm_ratings(eta, c(-1, 0, 1), rating_min = 1, uniforms = c(.5, .5))
#' # The stricter rater gives a 2 instead of a 3 in this draw.
#' # Each row may instead use its own steps.
#' steps <- rbind(c(-1, 0, 1), c(-1, .2, .8))
#' simulate_mfrm_ratings(eta, steps, rating_min = 1, uniforms = c(.5, .5))
#' @seealso \code{\link{simulate.mfrm_fit}}, \code{\link{mfrm_batch_fit}}
#' @export
simulate_mfrm_ratings <- function(eta, thresholds, rating_min = 0L, uniforms = NULL) {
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
  if (!is.numeric(rating_min) || is.object(rating_min) || !is.null(dim(rating_min)) ||
      length(rating_min) != 1L || !is.finite(rating_min) || rating_min != trunc(rating_min) ||
      rating_min < -.Machine$integer.max || rating_min > .Machine$integer.max - k_max)
    stop("rating_min and the highest score must be representable integers.", call. = FALSE)
  if (!is.null(uniforms) &&
      (!is.numeric(uniforms) || is.object(uniforms) || !is.null(dim(uniforms)) ||
       length(uniforms) != n || any(!is.finite(uniforms) | uniforms < 0 | uniforms > 1)))
    stop("Supply one value in [0, 1] per rating in uniforms.", call. = FALSE)

  eta <- as.double(eta)
  if (!per_row) steps <- cumsum(as.double(thresholds))
  weights <- matrix(0, n, k_max + 1L)
  maximum <- numeric(n)
  step_sum <- 0
  for (k in seq_len(k_max)) {
    step_sum <- if (per_row) step_sum + thresholds[, k] else steps[k]
    value <- eta * k - step_sum
    if (any(!is.finite(value)))
      stop("The generating parameters are too large for finite category logits.", call. = FALSE)
    weights[, k + 1L] <- value
    maximum <- pmax.int(maximum, value)
  }
  for (k in seq_len(k_max + 1L)) weights[, k] <- exp(weights[, k] - maximum)
  if (is.null(uniforms)) uniforms <- stats::runif(n)
  # Preserve arithmetic order and ties when replaying shared planning draws.
  target <- uniforms * rowSums(weights)
  cumulative <- numeric(n)
  score <- rep.int(as.integer(rating_min), n)
  for (k in seq_len(k_max)) {
    cumulative <- cumulative + weights[, k]
    score <- score + (target >= cumulative)
  }
  score
}
