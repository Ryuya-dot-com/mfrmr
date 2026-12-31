#' Simulate rubric scores from known abilities, severities and steps
#'
#' How would a stricter rater change the scores on a given rubric?
#' Supply one predictor (`eta`) in logits per planned rating, with shared
#' step thresholds for a rating scale model (RSM) or one row of steps per
#' rating for a partial credit model (PCM). The result is a vector of grades
#' in the same order as the predictors. For a fitted model, use `simulate(fit)`.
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
#' @param rating_levels All K + 1 numeric rubric grades in increasing order.
#'   Omit \code{rating_min} when supplying these grades. The thresholds still
#'   describe adjacent steps in logits, even if grade spacing varies.
#'
#' @return Ratings in input order. By default, integers from \code{rating_min}
#'   through \code{rating_min + K}. With \code{rating_levels}, a numeric
#'   vector of the selected grades. Names on supplied uniforms are retained.
#' @details The log odds of category k versus k - 1 equal the predictor
#'   minus step k, counting from zero before adding \code{rating_min}.
#'   Higher severity therefore lowers expected scores. The sampler uses
#'   the upper category at an exact cumulative boundary, preserving the
#'   convention for planning simulations. Uniforms of 0 and 1 always give
#'   the lowest and highest permitted scores, respectively. The fitted-model method
#'   \code{simulate(fit)} uses the lower category at an exact tie.
#'
#'   To compare assignment plans, keep one predictor, threshold row and
#'   random draw per planned rating, then subset all three with the same
#'   row indices. Reuse each person's ability. Refit competing models to
#'   the same generated scores, with the declared category range even
#'   if some scores never occur. Changing the population assumptions can
#'   change person estimates and classifications.
#'
#'   A matched draw holds the random part constant to illustrate a change
#'   in the predictor. To study independent ratings, draw separate uniforms
#'   for each rating or omit `uniforms`. Use `set.seed()` before drawing
#'   samples when the simulation must be reproducible.
#' @examples
#' # One performance, two raters. A larger severity lowers the predictor.
#' severity <- c(0, 1)
#' eta <- 0.5 - severity
#' marks <- simulate_mfrm_ratings(eta, c(-1, 0, 1), rating_min = 1,
#'                                uniforms = c(.5, .5))
#' data.frame(severity, eta, marks)
#'
#' # Keep the same draws. Only the labels change, from 3 and 2 to 2 and 1.5.
#' grades <- seq(1, 2.5, by = .5)
#' half <- simulate_mfrm_ratings(eta, c(-1, 0, 1), uniforms = c(.5, .5),
#'                               rating_levels = grades)
#' half
#' stopifnot(all(half == grades[marks]))
#'
#' # Each row may instead use its own steps.
#' steps <- rbind(c(-1, 0, 1), c(-1, .2, .8))
#' simulate_mfrm_ratings(eta, steps, rating_min = 1, uniforms = c(.5, .5))
#'
#' # Two criteria, each scored by both raters. Retain rater 1 on both.
#' index <- c(1, 3)
#' eta <- rep(eta, 2)
#' thresholds <- steps[c(1, 1, 2, 2), ]
#' u <- c(.1, .2, .6, .8)
#' full <- simulate_mfrm_ratings(eta, thresholds, uniforms = u)
#' partial <- simulate_mfrm_ratings(eta[index], thresholds[index, ], uniforms = u[index])
#' identical(full[index], partial)
#' @seealso \code{\link{simulate.mfrm_fit}}, \code{\link{mfrm_batch_fit}}
#' @export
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
