.mfrm_sample_categories <- function(probs, step_group0, step_cat_min, step_cat_max, rating_min, u_vec) {
  n_rows <- nrow(probs)
  n_cat <- ncol(probs)
  nsim <- length(u_vec) %/% n_rows
  if (n_cat <= 1L) {
    return(matrix(as.integer(rating_min), nrow = n_rows, ncol = nsim))
  }
  cdf <- matrix(0.0, nrow = n_rows, ncol = n_cat - 1L)
  acc <- numeric(n_rows)
  for (k in seq_len(n_cat - 1L)) {
    acc <- acc + probs[, k]
    cdf[, k] <- acc
  }
  grp <- step_group0 + 1L
  cmin <- step_cat_min[grp]
  cmax <- step_cat_max[grp]
  for (k in seq_len(n_cat - 1L)) {
    cdf[k <= cmin, k] <- 0.0
    cdf[k > cmax, k] <- 1.0
  }
  cdf[] <- pmin(1.0, pmax(0.0, cdf))
  offset <- matrix(0L, nrow = n_rows, ncol = nsim)
  for (k in seq_len(n_cat - 1L)) {
    offset <- offset + (u_vec > cdf[, k])
  }
  matrix(as.integer(rating_min + offset), nrow = n_rows, ncol = nsim)
}

.mfrm_population_person_means <- function(object, persons, person_data = NULL) {
  enc <- object$encoding
  if (!identical(object$method, "MML") || is.null(object$population)) {
    stop("Population simulation (`ability = 'population'`) requires an 'MML' calibration.", call. = FALSE)
  }
  sigma <- object$population$sigma %||% enc$fixed_sigma
  if (!is.numeric(sigma) || length(sigma) != 1L || !is.finite(sigma) || sigma < 0) {
    stop("Calibration has an unavailable population SD.", call. = FALSE)
  }
  if (!identical(enc$pop_mode, 1L) || !length(enc$pop_col_names)) {
    return(list(mu = rep(0.0, length(persons)), sigma = as.double(sigma)))
  }
  beta <- object$population$coefficients
  if (any(!is.finite(beta))) {
    stop("Calibration has unavailable population regression coefficients.", call. = FALSE)
  }
  if (identical(enc$pop_col_names, "(Intercept)") && is.null(person_data)) {
    return(list(mu = rep(unname(beta[["(Intercept)"]]), length(persons)), sigma = as.double(sigma)))
  }
  if (!is.null(person_data)) {
    if (is.null(enc$pop_terms)) {
      if (identical(enc$pop_col_names, "(Intercept)")) {
        return(list(mu = rep(unname(beta[["(Intercept)"]]), length(persons)), sigma = as.double(sigma)))
      }
      stop("Calibration does not store population covariate terms.", call. = FALSE)
    }
    if (!is.data.frame(person_data) || !enc$person_id %in% names(person_data)) {
      stop("`person_data` must be a data.frame containing person ID column '", enc$person_id, "'.", call. = FALSE)
    }
    ids <- .mfrm_unique_covariate_ids(person_data[[enc$person_id]], "`person_data`")
    m_pd <- match(persons, ids)
    if (anyNA(m_pd)) {
      stop("Missing population covariates in `person_data` for Person ID(s): ",
           paste(unique(persons[is.na(m_pd)]), collapse = ", "), ".", call. = FALSE)
    }
    .mfrm_require_covariates(enc$pop_terms, person_data, "`person_data`")
    mm_p <- .mfrm_population_matrix(enc, person_data[m_pd, , drop = FALSE])
    mu <- as.double(mm_p %*% beta)
    if (any(!is.finite(mu))) {
      stop("Missing or non-finite population covariate values in `person_data`.", call. = FALSE)
    }
    return(list(mu = mu, sigma = as.double(sigma)))
  }
  m_old <- match(persons, enc$person_levels)
  if (anyNA(m_old) || nrow(enc$pop_X_mat) != length(enc$person_levels)) {
    stop("Supply `person_data` for new Person IDs under a covariate population model.", call. = FALSE)
  }
  mm_old <- enc$pop_X_mat[m_old, , drop = FALSE]
  list(mu = as.double(mm_old %*% beta), sigma = as.double(sigma))
}

#' Simulate Ordered Ratings from a Fitted Many-Facet Rasch Calibration
#'
#' Generates simulated rubric responses on the calibration's retained
#' assignment or a supplied `newdata` assignment for `"RSM"` and `"PCM"` fits,
#' holding the fitted calibration parameters fixed.
#'
#' @param object A fitted `"RSM"` or `"PCM"` calibration from [fit_mfrm()].
#' @param nsim Positive integer number of simulated datasets (default `1L`).
#' @param seed Optional single integer random seed. When supplied, `.Random.seed`
#'   is restored on exit, matching [stats::simulate()].
#' @param newdata Optional assignment `data.frame` containing the fitted person
#'   and base-facet columns (and optional weight column). Defaults to the
#'   retained calibration data. Rows with missing/blank identifiers or zero
#'   observation weight are preserved at their row positions as `NA`.
#' @param ability `"conditional"` (default, conditioning on supplied `theta` or
#'   fitted person estimates) or `"population"` (drawing one latent ability per
#'   unique person in each replication from an `"MML"` person distribution and
#'   sharing that draw across all of that person's ratings).
#' @param theta Optional numeric vector of latent abilities for
#'   `ability = "conditional"`: either named by Person ID, of length 1, or of
#'   length `nrow(newdata)`.
#' @param person_data Optional person-covariate `data.frame` for new persons
#'   when `ability = "population"` and `object` uses `population_formula`.
#' @param facet_data Optional facet-covariate `data.frame` (or named list) for
#'   unseen explanatory facet levels when `object` uses `facet_formulas`.
#' @param ... Unused; must be empty.
#' @details
#' `simulate.mfrm_fit()` uses the same C++ category-probability kernel as
#' [predict.mfrm_fit()] and respects declared `category_support` bounds on each
#' step group. Calibration parameters (facet locations, interactions, steps, and
#' any MML population parameters) are treated as fixed (`calibration_uncertainty = "fixed"`
#' in `attr(result, "mfrm_simulation")`). The returned `nsim`-column data frame
#' preserves input `row.names` and can be converted with `as.matrix()` for
#' `score_matrix` in [mfrm_batch_fit()] when all rows are active.
#'
#' @return A `data.frame` with `nrow(newdata)` rows (or `object$n_obs` rows when
#'   `newdata = NULL`) and `nsim` columns named `sim_1`, ...,
#'   `sim_<nsim>`, carrying `"seed"` and `"mfrm_simulation"` attributes.
#'   Values are the original grades when `rating_levels` was specified
#'   and integer categories otherwise.
#' @seealso [simulate_mfrm_ratings()] for known predictors and thresholds,
#'   [fit_mfrm()], [mfrm_batch_fit()], [mfrm_plan_comparison()]
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                  method = "MML", rating_min = 1, rating_max = 4)
#' # Rows follow rating assignments. Each column is a complete replication.
#' sim_cond <- simulate(fit, nsim = 3, seed = 42)
#' head(sim_cond)
#'
#' # Draw new person abilities once per person per replication from the MML prior
#' sim_pop <- simulate(fit, nsim = 3, seed = 43, ability = "population")
#' head(sim_pop)
#' attr(sim_pop, "mfrm_simulation", exact = TRUE)
#' # Means in score units illustrate random variation. Three draws cannot
#' # establish bias, interval coverage or model adequacy.
#' rbind(fixed_people = colMeans(sim_cond), new_draws = colMeans(sim_pop))
#' @export
simulate.mfrm_fit <- function(object,
                              nsim = 1L,
                              seed = NULL,
                              newdata = NULL,
                              ability = c("conditional", "population"),
                              theta = NULL,
                              person_data = NULL,
                              facet_data = NULL,
                              ...) {
  .mfrm_validate_fit(object)
  rlang::check_dots_empty()
  if (!object$model %in% c("RSM", "PCM")) {
    stop("simulate.mfrm_fit() currently supports 'RSM' and 'PCM' calibrations.", call. = FALSE)
  }
  readiness <- summary(object)$readiness
  if (!isTRUE(readiness$ready)) {
    stop("Calibration is not ready for simulation: ",
         paste(readiness$reason_codes, collapse = ", "), ".", call. = FALSE)
  }
  nsim <- .mfrm_validate_count(nsim, "nsim", lower = 1L)
  ability <- match.arg(ability)

  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (had_seed) {
    R.seed <- get(".Random.seed", envir = .GlobalEnv)
  }
  if (is.null(seed)) {
    if (!had_seed) {
      stats::runif(1L)
    }
    RNGstate <- get(".Random.seed", envir = .GlobalEnv)
  } else {
    if (!is.numeric(seed) || is.complex(seed) || is.object(seed) || !is.null(dim(seed)) ||
        length(seed) != 1L || !is.finite(seed) || seed != floor(seed) ||
        abs(seed) > .Machine$integer.max) {
      stop("`seed` must be a single finite integer.", call. = FALSE)
    }
    if (had_seed) {
      on.exit(assign(".Random.seed", R.seed, envir = .GlobalEnv), add = TRUE)
    } else {
      on.exit(if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
        rm(".Random.seed", envir = .GlobalEnv)
      }, add = TRUE)
    }
    seed_int <- as.integer(seed)
    set.seed(seed_int)
    RNGstate <- structure(seed_int, kind = as.list(RNGkind()))
  }

  enc <- object$encoding
  person_col <- enc$person_col
  facets <- enc$base_facets
  id_cols <- c(person_col, facets)

  if (is.null(newdata)) {
    target <- enc$retained_data
    row_ids <- rownames(target)
    w_vec <- as.double(enc$weight)
    has_th_low <- has_th_up <- FALSE
  } else {
    if (!is.data.frame(newdata) || !nrow(newdata)) {
      stop("`newdata` must be a nonempty data.frame.", call. = FALSE)
    }
    .mfrm_check_columns(newdata, c(id_cols, enc$weight_col, "theta", "Theta"), "`newdata`")
    miss_cols <- setdiff(id_cols, names(newdata))
    if (length(miss_cols)) {
      stop("`newdata` is missing required column(s): ", paste(miss_cols, collapse = ", "), ".", call. = FALSE)
    }
    target <- newdata
    row_ids <- rownames(newdata)
    if (!is.null(enc$missing_codes) && !isFALSE(enc$missing_codes) &&
        !(isTRUE(enc$missing_codes) || identical(tolower(as.character(enc$missing_codes)), "default"))) {
      target <- recode_missing_codes(target, columns = id_cols, codes = enc$missing_codes, verbose = FALSE)
    }
    w_vec <- if (!is.null(enc$weight_col) && enc$weight_col %in% names(target)) {
      w_raw <- .mfrm_extract_weights(target, enc$weight_col)
      if (anyNA(w_raw) || any(!is.finite(w_raw)) || any(w_raw < 0)) {
        stop("Observation weights in `newdata` must be finite and nonnegative.", call. = FALSE)
      }
      as.double(w_raw)
    } else {
      rep(1.0, nrow(target))
    }
    model_cols <- unique(c(id_cols, enc$score_col, enc$weight_col))
    has_th_low <- "theta" %in% names(target) && !("theta" %in% model_cols)
    has_th_up <- "Theta" %in% names(target) && !("Theta" %in% model_cols)
  }

  n_total <- nrow(target)
  missing_id <- rep(FALSE, n_total)
  for (col in id_cols) {
    vals <- target[[col]]
    if (is.list(vals) || !is.null(dim(vals))) {
      stop("Identifier column '", col, "' must be an atomic vector.", call. = FALSE)
    }
    chr <- trimws(as.character(vals))
    missing_id <- missing_id | is.na(vals) | !nzchar(chr)
  }
  active <- !missing_id & (w_vec > 0)
  n_act <- sum(active)

  out_mat <- matrix(NA_integer_, nrow = n_total, ncol = nsim)
  ability_mode <- ability
  n_unique_persons <- 0L

  if (n_act > 0L) {
    act_df <- target[active, , drop = FALSE]
    if (!is.null(enc$trimmed_ids)) {
      act_df <- .mfrm_normalize_ids(act_df, id_cols)$data
    }
    rows <- .mfrm_newdata_parameters(object, act_df, facet_data = facet_data)
    act_persons <- as.character(act_df[[person_col]])
    u_persons <- unique(act_persons)
    n_unique_persons <- length(u_persons)
    sform <- enc$slope_formula %||% 0L

    if (identical(ability, "population")) {
      if (!is.null(theta) || has_th_low || has_th_up) {
        stop("Omit `theta` (and ability columns in `newdata`) when `ability = 'population'`, or use `ability = 'conditional'`.",
             call. = FALSE)
      }
      if (isTRUE(enc$all_persons_anchored) || !is.finite(object$population$sigma)) {
        stop("No population distribution is available because all person abilities are fixed by anchor. Use `ability = 'conditional'` or supply `theta`.",
             call. = FALSE)
      }
      pop_par <- .mfrm_population_person_means(object, u_persons, person_data = person_data)
      fixed_idx <- if (length(enc$person_anchor)) {
        m_fix <- match(u_persons, enc$person_levels)
        ifelse(!is.na(m_fix) & is.finite(enc$person_anchor[m_fix]), enc$person_anchor[m_fix], NA_real_)
      } else {
        rep(NA_real_, n_unique_persons)
      }
      p_idx <- match(act_persons, u_persons)
      act_sim <- matrix(NA_integer_, nrow = n_act, ncol = nsim)
      for (s in seq_len(nsim)) {
        th_p <- pop_par$mu + pop_par$sigma * stats::rnorm(n_unique_persons)
        keep_fix <- is.finite(fixed_idx)
        if (any(keep_fix)) th_p[keep_fix] <- fixed_idx[keep_fix]
        th_row <- th_p[p_idx]
        ev <- .mfrm_eval_row_predictions(
          eta_vec = th_row + rows$offset,
          step_cum = object$step_cumulative,
          step_group0 = rows$group,
          step_cat_min = enc$step_cat_min,
          step_cat_max = enc$step_cat_max,
          rating_min = enc$rating_min,
          alpha_vec = rows$alpha,
          theta_vec = th_row,
          base_eta_vec = rows$offset,
          slope_formula = sform
        )
        act_sim[, s] <- .mfrm_sample_categories(
          ev$probs, rows$group, enc$step_cat_min, enc$step_cat_max,
          enc$rating_min, stats::runif(n_act)
        )[, 1L]
      }
      out_mat[active, ] <- act_sim
      ability_mode <- paste0("population_", object$population$mode %||% "estimated")
    } else {
      if (!is.null(person_data)) {
        stop("`person_data` is only used when `ability = 'population'`.", call. = FALSE)
      }
      if (!is.null(theta)) {
        if (!is.numeric(theta) || is.factor(theta) || is.object(theta) || is.complex(theta) || !is.null(dim(theta))) {
          stop("`theta` must be a numeric vector of latent abilities.", call. = FALSE)
        }
        if (!is.null(names(theta))) {
          th_nms <- names(theta)
          if (anyNA(th_nms) || any(!nzchar(trimws(th_nms))) || anyDuplicated(th_nms)) {
            stop("Named `theta` must have unique, non-empty Person IDs.", call. = FALSE)
          }
          m_th <- match(act_persons, th_nms)
          if (anyNA(m_th)) {
            stop("Named `theta` is missing Person ID(s): ",
                 paste(unique(act_persons[is.na(m_th)]), collapse = ", "), ".", call. = FALSE)
          }
          th_row <- as.double(unname(theta[m_th]))
        } else {
          th_all <- .mfrm_validate_ability_input(theta, n_total, "`theta`")
          th_row <- th_all[active]
        }
        ability_mode <- "supplied"
      } else if (has_th_low || has_th_up) {
        if (has_th_low && has_th_up) {
          v_low <- .mfrm_validate_ability_input(target[["theta"]], n_total, "`newdata$theta`")
          v_up <- .mfrm_validate_ability_input(target[["Theta"]], n_total, "`newdata$Theta`")
          if (!isTRUE(all.equal(v_low[active], v_up[active]))) {
            stop("theta and Theta specify different abilities; supply one ability column.", call. = FALSE)
          }
        }
        col_th <- if (has_th_low) "theta" else "Theta"
        th_all <- .mfrm_validate_ability_input(target[[col_th]], n_total, paste0("`newdata$", col_th, "`"))
        th_row <- th_all[active]
        ability_mode <- "supplied"
      } else if (is.null(newdata)) {
        th_row <- object$person$Estimate[enc$person0[active] + 1L]
        ability_mode <- "conditional_fitted"
      } else {
        m_p <- match(act_persons, object$person$Person)
        if (anyNA(m_p)) {
          stop("Unknown Person ID(s) in `newdata` for conditional simulation: ",
               paste(unique(act_persons[is.na(m_p)]), collapse = ", "),
               ". Supply `theta` or use `ability = 'population'`.", call. = FALSE)
        }
        th_row <- object$person$Estimate[m_p]
        ability_mode <- "conditional_fitted"
      }
      if (any(!is.finite(th_row))) {
        stop("Non-finite ability values encountered in simulation (for example, extreme JML scores); supply finite `theta` or use `ability = 'population'` with an MML fit.",
             call. = FALSE)
      }
      ev <- .mfrm_eval_row_predictions(
        eta_vec = th_row + rows$offset,
        step_cum = object$step_cumulative,
        step_group0 = rows$group,
        step_cat_min = enc$step_cat_min,
        step_cat_max = enc$step_cat_max,
        rating_min = enc$rating_min,
        alpha_vec = rows$alpha,
        theta_vec = th_row,
        base_eta_vec = rows$offset,
        slope_formula = sform
      )
      out_mat[active, ] <- .mfrm_sample_categories(
        ev$probs, rows$group, enc$step_cat_min, enc$step_cat_max,
        enc$rating_min, stats::runif(n_act * nsim)
      )
    }
  } else if (identical(ability, "population") && !identical(object$method, "MML")) {
    stop("Population simulation (`ability = 'population'`) requires an 'MML' calibration.", call. = FALSE)
  }

  if (!is.null(enc$rating_levels))
    out_mat[] <- enc$rating_levels[out_mat + 1L]
  colnames(out_mat) <- paste0("sim_", seq_len(nsim))
  val <- as.data.frame(out_mat, stringsAsFactors = FALSE)
  if (!is.null(row_ids) && length(row_ids) == n_total && !anyDuplicated(row_ids) && !anyNA(row_ids)) {
    rownames(val) <- row_ids
  }
  attr(val, "seed") <- RNGstate
  attr(val, "mfrm_simulation") <- list(
    model = object$model,
    estimator = object$method,
    ability_mode = ability_mode,
    calibration_uncertainty = "fixed",
    n_persons = n_unique_persons,
    n_active_rows = as.integer(n_act),
    n_missing_rows = as.integer(n_total - n_act)
  )
  val
}

# Keep the pilot assignment, constraints and population model on every refit.
.mfrm_refit_scores <- function(fit, scores) {
  e <- fit$encoding
  if (!is.null(e$rating_levels)) scores <- .mfrm_rating_codes(scores, e$rating_levels)
  e$score0 <- as.integer(scores - e$rating_min)
  e$retained_data[[e$score_col]] <- scores
  .mfrm_check_mml_population_boundary(e)
  .mfrm_refit_encoded(fit, e)
}

.mfrm_population_draws <- function(fit, reps, seed, one) {
  # Bound score storage without restarting the random stream between batches.
  with_preserved_rng_seed(seed, {
    batch <- min(32L, ceiling(1e6 / fit$encoding$n_obs))
    blocks <- lapply(seq.int(1L, reps, by = batch), function(first) {
      y <- stats::simulate(fit, nsim = min(batch, reps - first + 1L), ability = "population")
      do.call(rbind, lapply(seq_along(y), function(j) one(y[[j]], first + j - 1L)))
    })
    do.call(rbind, blocks)
  })
}
