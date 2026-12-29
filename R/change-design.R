# Two-occasion location contrasts. Preserve the planned target population even
# when a subsequent calibration loses a target or an entire occasion.
.mfrm_change_column <- function(data, name) {
  if (!is.character(name) || length(name) != 1L || !name %in% names(data))
    stop("Select an existing column by name.", call. = FALSE)
  x <- data[[name]]
  if (!is.atomic(x) || !is.null(dim(x)) || anyNA(x))
    stop("Expected complete identifiers in ", name, ".", call. = FALSE)
  x <- .mfrm_id_labels(x, name)
  if (any(!nzchar(x) | trimws(x) != x))
    stop("Blank or whitespace-padded identifier in ", name, ".", call. = FALSE)
  x
}

.mfrm_change_key <- function(id, occasion) {
  escape <- function(x) gsub("@", "%40", gsub("%", "%25", x, fixed = TRUE), fixed = TRUE)
  paste0(escape(id), "@", escape(occasion))
}

mfrm_change_design <- function(data, target, reference, occasion, occasions,
                               group = NULL, difference = NULL, reference_by_occasion = FALSE) {
  if (!is.data.frame(data) || !nrow(data) || anyDuplicated(names(data)) ||
      any(c("ChangeTarget", "ChangeReference") %in% names(data)))
    stop("Supply a nonempty table without duplicate or reserved change columns.", call. = FALSE)
  if (anyDuplicated(c(target, reference, occasion, group)))
    stop("Target, reference, occasion and group need distinct columns.", call. = FALSE)
  if (!is.logical(reference_by_occasion) || length(reference_by_occasion) != 1L ||
      is.na(reference_by_occasion))
    stop("reference_by_occasion must be TRUE or FALSE.", call. = FALSE)
  id <- .mfrm_change_column(data, target)
  ref <- .mfrm_change_column(data, reference)
  period <- .mfrm_change_column(data, occasion)
  occasions <- .mfrm_id_labels(occasions, "occasions")
  if (length(occasions) != 2L || anyNA(occasions) || any(!nzchar(trimws(occasions))) ||
      anyDuplicated(occasions) || !all(period %in% occasions))
    stop("Specify baseline and follow-up, in that order, and select only those occasions.", call. = FALSE)
  ids <- .mfrm_sort_radix(unique(id))
  data$ChangeTarget <- .mfrm_change_key(id, period)
  data$ChangeReference <- if (reference_by_occasion) .mfrm_change_key(ref, period) else ref
  key <- data.frame(Target = rep(ids, 2L), Occasion = rep(occasions, each = length(ids)))
  key$Level <- .mfrm_change_key(key$Target, key$Occasion)
  weights <- function(members) {
    n <- length(members)
    stats::setNames(rep(c(-1, 1) / n, each = n),
                    .mfrm_change_key(rep(members, 2L), rep(occasions, each = n)))
  }
  if (is.null(group)) {
    if (!is.null(difference)) stop("A group column is required for difference.", call. = FALSE)
    w <- stats::setNames(lapply(ids, weights), paste0("individual:", ids))
    w$mean <- weights(ids)
  } else {
    membership <- unique(data.frame(id = id, group = .mfrm_change_column(data, group)))
    if (anyDuplicated(membership$id))
      stop("Each target must belong to the same group at both occasions.", call. = FALSE)
    groups <- split(membership$id, membership$group)
    by_group <- lapply(groups, weights)
    w <- stats::setNames(by_group, paste0("group:", names(groups)))
    w$mean <- do.call(c, unname(by_group)) / length(groups)
    if (!is.null(difference)) {
      difference <- .mfrm_id_labels(difference, "difference")
      if (length(difference) != 2L || anyDuplicated(difference) || !all(difference %in% names(groups)))
        stop("Choose two distinct observed groups for the first-minus-second difference.", call. = FALSE)
      w$difference <- c(by_group[[difference[1L]]], -by_group[[difference[2L]]])
    }
  }
  structure(list(data = data, levels = key, contrasts = w, target = target,
                 reference = reference, occasion = occasion, occasions = occasions,
                 reference_by_occasion = reference_by_occasion, group = group,
                 difference = difference), class = "mfrm_change_design")
}

mfrm_change_estimates <- function(fit, design, level = 0.95, tolerance = NULL,
                                  p_adjust = NULL) {
  .mfrm_validate_fit(fit)
  .mfrm_validate_interval_level(level)
  if (!inherits(design, "mfrm_change_design") ||
      !identical(fit$encoding$person_col, "ChangeReference") ||
      !"ChangeTarget" %in% fit$encoding$base_facets)
    stop("Fit the prepared ChangeReference and ChangeTarget columns.", call. = FALSE)
  ids <- as.character(fit$facets$Level[fit$facets$Facet == "ChangeTarget"])
  pairs <- function(d) .mfrm_change_key(d$ChangeTarget, d$ChangeReference)
  if (!all(ids %in% design$levels$Level) ||
      !all(pairs(fit$encoding$retained_data) %in% pairs(design$data)))
    stop("Fitted levels or links do not match the supplied change design.", call. = FALSE)
  w <- design$contrasts
  available <- vapply(w, function(x) all(names(x) %in% ids), logical(1))
  result <- data.frame(Contrast = names(w), Estimate = NA_real_, SE = NA_real_,
                       Lower = NA_real_, Upper = NA_real_, Level = level,
                       Status = "unobserved_contrast_level",
                       LinkBasis = NA_character_, SharedPersons = NA_integer_)
  if (fit$method == "MML") {
    result$WithinPersonSupport <- result$SinglePerson <- NA
    result$ComparedPersons <- NA_integer_
  }
  if (fit$method == "CML") result$CMLNonExtremeSharedPersons <- NA_integer_
  if (any(available)) {
    measured <- mfrm_contrasts(fit, w[available], facet = "ChangeTarget", level = level)$estimates
    result[match(measured$Contrast, result$Contrast), ] <- measured[names(result)]
  }
  # For simple changes, contrast signs separate the occasions. For a
  # difference of changes, both signs occur at each occasion.
  result$SharedReferences <- result$SharedPersons
  if (isTRUE(available["difference"])) {
    d <- fit$encoding$retained_data
    use <- fit$encoding$weight > 0 & d$ChangeTarget %in% names(w$difference)
    pre <- d$ChangeTarget %in% design$levels$Level[design$levels$Occasion == design$occasions[1L]]
    result$SharedReferences[result$Contrast == "difference"] <- length(intersect(
      d$ChangeReference[use & pre], d$ChangeReference[use & !pre]))
  }
  result <- .mfrm_contrast_output(result, tolerance)
  no_overlap <- which(result$SharedReferences == 0L & result$Status == "provided")
  if (length(no_overlap)) result$NextCheck[no_overlap] <- trimws(paste(
    result$NextCheck[no_overlap], "No reference spans both occasions among the compared targets."))
  if (is.null(p_adjust)) return(result)
  .mfrm_change_tests(result, match.arg(p_adjust, stats::p.adjust.methods))
}

.mfrm_change_tests <- function(result, method) {
  # Only the prespecified individual (or group) changes form the test family.
  family <- startsWith(result$Contrast, "individual:") | startsWith(result$Contrast, "group:")
  test <- family & result$Status %in% "provided" & is.finite(result$Estimate) &
    is.finite(result$SE) & result$SE > 0
  result$pValue <- result$pAdj <- NA_real_
  result$pValue[test] <- 2 * stats::pnorm(-abs(result$Estimate[test] / result$SE[test]))
  result$pAdj[test] <- stats::p.adjust(result$pValue[test], method = method, n = sum(family))
  result$Adjustment <- ifelse(family, method, NA_character_)
  result$FamilySize <- ifelse(family, sum(family), NA_integer_)
  result
}
