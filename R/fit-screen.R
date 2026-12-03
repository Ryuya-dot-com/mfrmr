# One CSV-ready row per element. Apply exact, inclusive limits to stored values.
.mfrm_mnsq_status <- function(x, bounds, ready) {
  ifelse(!ready | !is.finite(x), "withheld",
         ifelse(x < bounds[1L], "below", ifelse(x > bounds[2L], "above", "within")))
}

.mfrm_fit_screen <- function(measures, fit, basis, bounds, readiness) {
  prefix <- if (basis == "posterior") "Post" else ""
  n <- nrow(measures)
  get_metric <- function(name) {
    x <- measures[[paste0(prefix, name, "MnSq")]] %||% measures[[paste0(prefix, name)]]
    if (is.null(x)) rep(NA_real_, n) else x
  }
  infit <- get_metric("Infit")
  outfit <- get_metric("Outfit")
  i <- .mfrm_mnsq_status(infit, bounds, readiness$ready)
  o <- .mfrm_mnsq_status(outfit, bounds, readiness$ready)
  flagged <- i %in% c("below", "above") | o %in% c("below", "above")
  flagged[!flagged & (i == "withheld" | o == "withheld")] <- NA
  reason <- if (!readiness$ready) paste(readiness$reason_codes, collapse = " | ") else
    ifelse(i == "withheld" | o == "withheld", "MnSq unavailable", "")
  enc <- fit$encoding
  persons <- ratings <- rep(NA_integer_, n)
  if (!is.null(enc$person0) && !is.null(enc$weight)) {
    use <- enc$weight > 0
    for (facet in unique(measures$Facet)) {
      idx <- which(measures$Facet == facet)
      if (facet == "Person") {
        level <- enc$person_levels[enc$person0[use] + 1L]
      } else {
        f <- match(facet, enc$facets)
        if (is.na(f)) next
        level <- enc$facet_levels[[f]][enc$facet_mat0[use, f] + 1L]
      }
      j <- match(level, measures$Level[idx])
      ratings[idx] <- tabulate(j, length(idx))
      distinct <- !duplicated(data.frame(j, person = enc$person0[use]))
      persons[idx] <- tabulate(j[distinct], length(idx))
    }
  }
  data.frame(measures[c("Facet", "Level")], Persons = persons, RatingRows = ratings,
             Infit = infit, Outfit = outfit, InfitStatus = i, OutfitStatus = o, Flagged = flagged,
             Lower = rep(bounds[1L], n), Upper = rep(bounds[2L], n), Basis = rep(basis, n),
             Unit = rep("individual rating", n), Reason = rep_len(reason, n))
}

# Explicit IDs distinguish an essay or occasion from the person who produced it.
.mfrm_rating_patterns <- function(fit, rater, criterion, unit) {
  enc <- fit$encoding
  if (!is.character(rater) || length(rater) != 1L || !is.character(criterion) ||
      length(criterion) != 1L || !all(c(rater, criterion) %in% enc$base_facets) ||
      (!is.null(unit) && !is.character(unit)))
    stop("Supply the rater and criterion facet names, and optional unit column names.", call. = FALSE)
  keys <- c(enc$person_col, unit, rater, criterion)
  if (anyDuplicated(keys) || enc$score_col %in% keys || !all(keys %in% names(enc$retained_data)))
    stop("Unit columns must be distinct retained identifiers in addition to the person.", call. = FALSE)
  use <- enc$weight > 0
  dat <- as.data.frame(enc$retained_data)[use, keys, drop = FALSE]
  if (anyNA(dat)) stop("A retained rating has a missing unit identifier.", call. = FALSE)
  names(dat) <- c("person", if (length(unit)) paste0("unit", seq_along(unit)), "Level", "criterion")
  dat$Score <- enc$rating_min + enc$score0[use]
  groups <- setdiff(names(dat), c("criterion", "Score"))
  categories <- dplyr::count(dat, .data$Level, .data$Score, name = "Ratings")
  by_unit <- dplyr::summarise(dplyr::group_by(dat, dplyr::across(dplyr::all_of(groups))),
    Criteria = dplyr::n_distinct(.data$criterion), Repeated = anyDuplicated(.data$criterion) > 0L,
    Same = dplyr::n_distinct(.data$Score) == 1L, .groups = "drop")
  units <- dplyr::summarise(dplyr::group_by(by_unit, .data$Level),
    Units = dplyr::n(), MultiCriterionUnits = sum(.data$Criteria >= 2L & !.data$Repeated),
    AllEqualUnits = sum(.data$Criteria >= 2L & !.data$Repeated & .data$Same),
    RepeatedCriterionUnits = sum(.data$Repeated), .groups = "drop")
  list(categories = as.data.frame(categories), units = as.data.frame(units),
       unit_columns = c(enc$person_col, unit))
}
