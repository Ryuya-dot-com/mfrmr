# Report a logistic-metric calibration on the normal (scaled-logistic) metric.
#
# mfrmr fits adjacent-category logits with scaling constant D = 1. Writing the
# same probabilities as D * slope * (theta - location - step), or as
# D * (slope * theta - location - step) for ability-only slopes, is a pure
# reparameterization: the likelihood, fitted probabilities and readiness are
# unchanged. Either the ability scale or the slope normalization can be kept.

.mfrm_convert_metric <- function(fit, constant = 1.7, preserve = c("ability", "slopes")) {
  .mfrm_validate_fit(fit)
  if (!is.numeric(constant) || is.complex(constant) || !is.null(dim(constant)) || length(constant) != 1L ||
      !is.finite(constant) || constant <= 0)
    stop("`constant` must be one finite positive scaling constant, such as 1.7 or 1.702.", call. = FALSE)
  preserve <- match.arg(preserve)
  gpcm <- identical(fit$model, "GPCM")
  if (!gpcm && identical(preserve, "ability"))
    stop("RSM and PCM slopes are fixed at one, so the normal metric rescales abilities. Use `preserve = \"slopes\"`.",
         call. = FALSE)
  enc <- fit$encoding
  ability_only <- gpcm && identical(enc$slope_type, "ability_only")
  # Factor applied to logit-scale abilities, locations and steps.
  location_factor <- if (identical(preserve, "slopes") || ability_only) 1 / constant else 1
  ability_factor <- if (identical(preserve, "slopes")) 1 / constant else 1
  # One slope family absorbs 1 / constant when abilities keep their scale: the
  # non-reference family, so a reference geometric mean of one is kept.
  slope_family <- NULL
  if (gpcm && identical(preserve, "ability")) {
    families <- enc$slope_facets
    slope_family <- if (length(families) > 1L) setdiff(families, enc$slope_reference %||% families[1L])[1L] else families[1L]
  }
  scale_cols <- function(df, cols, factor) {
    if (is.null(df) || !nrow(df) || factor == 1) return(df)
    for (nm in intersect(cols, names(df))) df[[nm]] <- df[[nm]] * factor
    df
  }
  logit_cols <- c("Estimate", "ModelSE", "RealSE", "SandwichSE", "ConditionalSE", "TransitionSE",
                  "ShrunkEstimate", "ShrunkSE")
  person <- scale_cols(as.data.frame(fit, component = "person"),
                       c("Estimate", "ModelSE", "RealSE", "ConditionalSE", "EAP", "PosteriorSD", "WLE", "WLE_SE"),
                       ability_factor)
  person <- person[intersect(c("Person", "Estimate", "ModelSE", "RealSE", "ConditionalSE", "EAP", "PosteriorSD",
                               "WLE", "WLE_SE", "WLEStatus", "ScoreMethod", "StepCalibrationStatus"), names(person))]
  facets <- scale_cols(as.data.frame(fit$facets), logit_cols, location_factor)
  facets <- facets[intersect(c("Facet", "Level", "Sign", "Estimate", "ModelSE", "RealSE", "SandwichSE",
                               "ShrunkEstimate", "ShrunkSE"), names(facets))]
  steps <- scale_cols(as.data.frame(fit$steps), logit_cols, location_factor)
  interactions <- scale_cols(.mfrm_checked_interactions(fit, .mfrm_readiness(fit)), logit_cols, location_factor)
  if (!is.null(interactions)) {
    interactions$Sign <- enc$facet_signs[match(interactions$FacetA, enc$base_facets)]
    interactions <- tibble::as_tibble(interactions)
  }
  slopes <- if (gpcm && !is.null(fit$slopes)) as.data.frame(fit$slopes) else NULL
  if (!is.null(slopes) && !is.null(slope_family)) {
    rows <- slopes$Facet == slope_family
    for (nm in intersect(c("Estimate", "ModelSE", "SandwichSE"), names(slopes)))
      slopes[[nm]][rows] <- slopes[[nm]][rows] / constant
    if ("LogEstimate" %in% names(slopes)) slopes$LogEstimate[rows] <- slopes$LogEstimate[rows] - log(constant)
  }
  population <- fit$population
  if (!is.null(population) && ability_factor != 1) {
    if (length(population$sigma)) population$sigma <- population$sigma * ability_factor
    if (length(population$variance)) population$variance <- population$variance * ability_factor^2
    if (length(population$coefficients)) population$coefficients <- population$coefficients * ability_factor
    population$table <- scale_cols(population$table, c("Estimate", "ModelSE", "SandwichSE"), ability_factor)
  }
  step_cumulative <- fit$step_cumulative * location_factor
  out <- list(
    metric = "normal",
    constant = constant,
    preserve = preserve,
    slope_type = if (gpcm) enc$slope_type else NA_character_,
    slope_family = slope_family,
    person = tibble::as_tibble(person),
    facets = tibble::as_tibble(facets),
    steps = tibble::as_tibble(steps),
    interactions = interactions,
    slopes = if (!is.null(slopes)) tibble::as_tibble(slopes),
    population = population,
    step_cumulative = step_cumulative,
    notes = c(
      sprintf("Category probabilities use the scaled logit %s with D = %g.",
              if (ability_only) "D * (slope * theta - location - step)" else "D * slope * (theta - location - step)",
              constant),
      if (identical(preserve, "ability"))
        sprintf("Abilities keep the logistic scale; the %s slopes are divided by D.", slope_family %||% "fitted")
      else "Slope normalization is kept; abilities, locations, steps and population parameters are divided by D.",
      "The likelihood, fitted probabilities, fit statistics, Fair(M) and readiness are unchanged."
    )
  )
  structure(out, class = c("mfrm_metric_conversion", "list"))
}

print.mfrm_metric_conversion <- function(x, ...) {
  cat("mfrmr calibration on the normal metric (D = ", format(x$constant), ", preserve = \"", x$preserve, "\")\n", sep = "")
  for (note in x$notes) cat("* ", note, "\n", sep = "")
  cat("Tables: person, facets, steps", if (!is.null(x$interactions)) ", interactions",
      if (!is.null(x$slopes)) ", slopes", ", population.\n", sep = "")
  invisible(x)
}
