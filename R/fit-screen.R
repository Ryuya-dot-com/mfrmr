.mfrm_residual_flags <- function(z) {
  flag <- abs(z) >= 2
  flag[!is.finite(z)] <- NA
  flag
}

.mfrm_count_flags <- function(flag) {
  if (all(is.na(flag))) NA_integer_ else sum(flag, na.rm = TRUE)
}

.mfrm_residual_note <- function(flag) {
  .mfrm_residual_summary(.mfrm_count_flags(flag), sum(!is.na(flag)), sum(is.na(flag)))
}

.mfrm_residual_summary <- function(unexpected, available, unavailable) {
  if (!available) return(sprintf("No evaluable standardized residuals (%d unavailable).", unavailable))
  sprintf("%d of %d evaluable ratings had an absolute standardized residual of at least 2 (%d unavailable).",
          unexpected, available, unavailable)
}

.mfrm_validate_whexact <- function(x) {
  if (!is.logical(x) || is.object(x) || !is.null(dim(x)) || length(x) != 1L || is.na(x))
    stop("`whexact` must be TRUE or FALSE for plug-in ZSTD.", call. = FALSE)
  isTRUE(x)
}

.mfrm_validate_zstd_limit <- function(zstd_limit, joint = FALSE) {
  if (!is.numeric(zstd_limit) || is.object(zstd_limit) || !is.null(dim(zstd_limit)) ||
      length(zstd_limit) != 1L || !is.finite(zstd_limit) || zstd_limit < 0 || (!joint && zstd_limit == 0)) {
    stop("`zstd_limit` must be a single finite ", if (joint) "nonnegative" else "positive",
         " number.", call. = FALSE)
  }
  as.double(zstd_limit)
}

# Keep conventional padding when it reproduces the input, otherwise
# print enough significant digits to recover the exact screening limit.
.mfrm_screen_number <- function(x, places = 2L) {
  label <- sprintf("%.*f", places, x)
  label[is.na(x)] <- NA_character_
  more <- is.finite(x) & as.numeric(label) != x
  label[more] <- sprintf("%.15g", x[more])
  more <- is.finite(x) & as.numeric(label) != x
  label[more] <- sprintf("%.17g", x[more])
  label
}

.mfrm_screen_band <- function(bounds) {
  paste0("[", paste(.mfrm_screen_number(bounds), collapse = ", "), "]")
}

.mfrm_fit_status <- function(x, bounds, ready) {
  ifelse(!ready | !is.finite(x), "withheld",
         ifelse(x < bounds[1L], "below", ifelse(x > bounds[2L], "above", "within")))
}

# Raw calibrations and older saved diagnostics keep plug-in values in the
# unprefixed columns. Preserve them when making posterior values primary.
.mfrm_fit_metrics <- c("InfitMnSq", "OutfitMnSq", "InfitZSTD", "OutfitZSTD")

# Only recorded settings establish the original screen. Both families of
# statistics can be present under either choice.
.mfrm_saved_fit_basis <- function(x, required = TRUE) {
  basis <- unique(c(x[["fit_method"]], x[["raters"]][["FitBasis"]],
                    x[["measures"]][["FitBasis"]], x[["fit_rules"]][["Basis"]],
                    x[["fit_settings"]][["Basis"]]))
  if (length(basis) == 1L && basis %in% c("plugin", "posterior")) return(basis)
  if (required)
    stop("Saved fit basis is missing or inconsistent. Run diagnose_mfrm() with the original fit_method.",
         call. = FALSE)
  NULL
}

.mfrm_zstd_correction <- function(fit, basis) {
  if (basis == "posterior") TRUE else fit$control$whexact %||% NA
}

.mfrm_on_fit_basis <- function(df, basis) {
  if (!basis %in% c("plugin", "posterior")) stop("Unknown fit basis.", call. = FALSE)
  n <- nrow(df)
  for (metric in .mfrm_fit_metrics) {
    backup <- paste0("Plugin", metric)
    post <- paste0("Post", metric)
    plug <- df[[backup]] %||% df[[metric]]
    if (is.null(plug) && endsWith(metric, "MnSq"))
      plug <- df[[sub("MnSq$", "", metric)]]
    if (is.null(plug)) plug <- rep(NA_real_, n)
    if (basis == "posterior") {
      df[[backup]] <- plug
      value <- df[[post]]
      if (is.null(value) && endsWith(metric, "MnSq"))
        value <- df[[sub("MnSq$", "", post)]]
      df[[metric]] <- value %||% rep(NA_real_, n)
    } else {
      df[[metric]] <- plug
      df[[backup]] <- NULL
    }
  }
  df$FitBasis <- rep(basis, n)
  df
}

.mfrm_fit_display <- function(df, basis) {
  df <- .mfrm_on_fit_basis(df, basis)
  extra <- c(paste0("Post", .mfrm_fit_metrics), paste0("Plugin", .mfrm_fit_metrics))
  df[setdiff(names(df), extra)]
}

# Use unrounded values for both questions. Either mean square can establish
# the exploratory flag. The joint rule needs ZSTD only for outlying Infit.
.mfrm_fit_rules <- function(x, bounds, zlim, ready, hold) {
  outside <- function(value) {
    flag <- value < bounds[1L] | value > bounds[2L]
    flag[!ready | !is.finite(value)] <- NA
    flag
  }
  i <- outside(x$InfitMnSq)
  m <- i | outside(x$OutfitMnSq)
  z <- x$InfitZSTD
  joint <- i & abs(z) >= zlim
  joint[is.na(i) | (i & !is.finite(z))] <- NA
  reason <- rep_len(hold, nrow(x))
  reason[is.na(reason) | !nzchar(reason)] <- "review_required"
  list(MnSqFlagged = m, JointFitFlagged = joint,
       MnSqReason = ifelse(!ready, reason, ifelse(is.na(m), "MnSq unavailable", "")),
       JointFitReason = ifelse(!ready, reason, ifelse(is.na(i), "Infit MnSq unavailable",
                               ifelse(is.na(joint), "Infit ZSTD unavailable", ""))))
}

.mfrm_fit_rule_counts <- function(x, basis, bounds, zlim) {
  if (!NROW(x)) return(NULL)
  facets <- unique(x$Facet)
  group <- match(x$Facet, facets)
  total <- tabulate(group, length(facets))
  count <- function(flag, rule, limit) {
    withheld <- tabulate(group[is.na(flag)], length(facets))
    flagged <- tabulate(group[which(flag)], length(facets))
    flagged[withheld == total] <- NA_integer_
    data.frame(Facet = facets, Rule = rule, Basis = basis, Lower = bounds[1L], Upper = bounds[2L],
               ZSTDLimit = limit, Total = total, Evaluated = total - withheld, Withheld = withheld,
               Flagged = flagged)
  }
  rbind(count(x$MnSqFlagged, "infit_or_outfit", NA_real_),
        count(x$JointFitFlagged, "infit_and_zstd", zlim))
}

.mfrm_fit_rule_note <- function(rules) {
  if (!NROW(rules)) return(NULL)
  rng <- .mfrm_screen_band(c(rules$Lower[1], rules$Upper[1]))
  zlim <- .mfrm_screen_number(rules$ZSTDLimit[rules$Rule == "infit_and_zstd"][1L], 1L)
  rate <- function(rule) {
    x <- rules[rules$Rule == rule, , drop = FALSE]
    sprintf("%s (%d withheld)", ifelse(x$Evaluated == 0L, "unavailable",
            sprintf("%d/%d", x$Flagged, x$Evaluated)), x$Withheld)
  }
  sprintf("%s fit (%s), MnSq outside %s. Infit or Outfit flagged %s. Infit and |Infit ZSTD| >= %s flagged %s.",
          rules$Facet[rules$Rule == "infit_or_outfit"], rules$Basis[1L], rng,
          rate("infit_or_outfit"), zlim, rate("infit_and_zstd"))
}

# Keep the historical display label only when it cannot name a facet.
.mfrm_screen_person_key <- function(enc, measures = NULL) {
  if (!"Person" %in% enc$base_facets) return("Person")
  if (!is.null(measures) && !enc$person_col %in% measures$Facet)
    stop("These saved diagnostics use Person for two roles. Run diagnose_mfrm() again on the fitted model.",
         call. = FALSE)
  enc$person_col
}

# One calculation supplies the element screen, per-statistic checks and Excel.
.mfrm_fit_screen <- function(measures, fit, basis, bounds, zstd_limit, readiness, digits, reference,
                             readiness_scope = "strict") {
  readiness_scope <- match.arg(readiness_scope %||% "strict", c("strict", "partial"))
  n <- nrow(measures)
  person_key <- .mfrm_screen_person_key(fit$encoding)
  metrics <- .mfrm_fit_metrics
  z_bounds <- c(-zstd_limit, zstd_limit)
  values <- unname(as.list(measures[metrics]))
  wh <- .mfrm_zstd_correction(fit, basis)
  limits <- list(bounds, bounds, z_bounds, z_bounds)

  local_rd <- readiness$local %||% .mfrm_local_readiness(fit, readiness)
  use_partial <- identical(readiness_scope, "partial") && !isTRUE(readiness$ready) &&
    identical(readiness$overall_status %||% local_rd$overall_status, "partial")
  comp_id <- rep(1L, n)
  el_status <- rep(if (isTRUE(readiness$ready)) "ready" else "review_required", n)
  el_reason <- rep("", n)
  row_ready <- rep(isTRUE(readiness$ready), n)
  if (n > 0L) {
    lf <- local_rd$facets
    lp <- local_rd$persons
    for (i in seq_len(n)) {
      if (identical(measures$Facet[i], person_key)) {
        k <- match(measures$Level[i], lp$Person)
        if (!is.na(k)) {
          comp_id[i] <- lp$ComponentId[k]
          el_status[i] <- lp$PersonStatus[k]
          el_reason[i] <- lp$Reason[k]
          if (use_partial) row_ready[i] <- isTRUE(lp$LocalReady[k])
        }
      } else {
        k <- which(lf$Facet == measures$Facet[i] & lf$Level == measures$Level[i])
        if (length(k)) {
          k <- k[1L]
          comp_id[i] <- lf$ComponentId[k]
          el_status[i] <- lf$ElementStatus[k]
          el_reason[i] <- lf$Reason[k]
          if (use_partial) row_ready[i] <- isTRUE(lf$LocalReady[k])
        }
      }
    }
  }

  status <- Map(function(val, lim) .mfrm_fit_status(val, lim, row_ready), values, limits)
  i <- status[[1L]]
  o <- status[[2L]]
  reason <- if (use_partial) {
    ifelse(!row_ready,
           ifelse(nzchar(el_reason), el_reason, el_status),
           ifelse(i == "withheld" | o == "withheld", "MnSq unavailable", ""))
  } else if (!readiness$ready) {
    rep_len(paste(readiness$reason_codes, collapse = " | "), n)
  } else {
    ifelse(i == "withheld" | o == "withheld", "MnSq unavailable", "")
  }
  rules <- .mfrm_fit_rules(measures, bounds, zstd_limit, row_ready, reason)
  enc <- fit$encoding
  persons <- ratings <- rep(NA_integer_, n)
  if (!is.null(enc$person0) && !is.null(enc$weight)) {
    use <- enc$weight > 0
    for (facet in unique(measures$Facet)) {
      idx <- which(measures$Facet == facet)
      if (facet == person_key) {
        level <- enc$person_levels[enc$person0[use] + 1L]
      } else {
        f <- match(facet, enc$facets)
        if (is.na(f)) next
        level <- enc$facet_levels[[f]][enc$facet_mat0[use, f] + 1L]
      }
      j <- match(level, measures$Level[idx])
      ratings[idx] <- tabulate(j, length(idx))
      distinct <- !.mfrm_cell_duplicates(data.frame(j, person = enc$person0[use]))
      persons[idx] <- tabulate(j[distinct], length(idx))
    }
  }
  screen <- data.frame(measures[c("Facet", "Level")], ComponentId = comp_id, ElementStatus = el_status,
    Persons = persons, RatingRows = ratings,
    Infit = values[[1L]], Outfit = values[[2L]], InfitStatus = i, OutfitStatus = o, Flagged = rules$MnSqFlagged,
    Lower = rep(bounds[1L], n), Upper = rep(bounds[2L], n), Basis = rep(basis, n),
    Unit = rep("individual rating", n), Reason = rep_len(reason, n),
    InfitZSTD = values[[3L]], OutfitZSTD = values[[4L]],
    InfitZSTDStatus = status[[3L]], OutfitZSTDStatus = status[[4L]], ZSTDLimit = rep(zstd_limit, n), rules)

  # Match the person label to Table 7 without overwriting a real facet.
  elements <- measures[c("Facet", "Level")]
  elements$ObsCount <- measures$ObsCount %||% rep(NA_real_, n)
  elements$Facet[elements$Facet == person_key] <- enc$person_col %||% "Person"
  if (!is.null(reference)) {
    if (is.data.frame(reference) && "FitBasis" %in% names(reference) &&
        any(!reference$FitBasis %in% basis))
      stop("Reference FitBasis differs from the selected method. Use the same fit_method for both tables.", call. = FALSE)
    ref <- .mfrm_fit_reference(elements, reference, metrics, enc$person_col %||% "Person", person_key)
  }
  checks <- do.call(rbind, lapply(seq_along(metrics), function(j) {
    metric <- metrics[j]
    bounds_j <- limits[[j]]
    flag <- function(x) ifelse(is.finite(x), x < bounds_j[1] | x > bounds_j[2], NA)
    value <- values[[j]]
    rounded <- round(value, digits)
    reason_j <- if (use_partial) {
      ifelse(!row_ready,
             ifelse(nzchar(el_reason), el_reason, el_status),
             ifelse(is.finite(value), "", "statistic_unavailable"))
    } else if (readiness$ready) {
      ifelse(is.finite(value), "", "statistic_unavailable")
    } else {
      rep_len(paste(readiness$reason_codes, collapse = "; "), n)
    }
    raw_flag <- ifelse(status[[j]] == "withheld", NA, status[[j]] != "within")
    tab <- data.frame(elements, Statistic = rep(metric, n), Lower = rep(bounds_j[1], n),
      Upper = rep(bounds_j[2], n), Value = value, Rounded = rounded, Flagged = raw_flag,
      RoundedFlagged = ifelse(is.na(raw_flag), NA, flag(rounded)), Reason = reason_j)
    tab$RoundingChanged <- tab$Flagged != tab$RoundedFlagged
    tab$Basis <- rep(basis, n)
    if (!is.null(reference)) {
      if ("ObsCount" %in% names(ref)) tab$ReferenceCount <- ref$ObsCount
      tab$Reference <- ref[[metric]]
      tab$ReferenceAtLimit <- ifelse(is.finite(tab$Reference), tab$Reference %in% bounds_j, NA)
      tab$ReferenceFlagged <- flag(tab$Reference)
      tab$ComparisonReason <- ref$reason
      unavailable <- !nzchar(ref$reason) & !is.finite(tab$Reference)
      tab$ComparisonReason[unavailable] <- "reference_statistic_unavailable"
      tab$Agree <- tab$Flagged == tab$ReferenceFlagged
      tab$AgreeRounded <- tab$RoundedFlagged == tab$ReferenceFlagged
      skip <- nzchar(tab$ComparisonReason)
      tab$Agree[skip] <- tab$AgreeRounded[skip] <- NA
    }
    tab
  }))
  grp <- .mfrm_group_indices_list(checks, c("Facet", "Statistic"))
  totals <- data.frame(
    Facet = grp$keys$Facet,
    Statistic = grp$keys$Statistic,
    Total = lengths(grp$rows),
    Available = vapply(grp$rows, function(i) sum(!is.na(checks$Flagged[i])), integer(1)),
    Withheld = vapply(grp$rows, function(i) sum(is.na(checks$Flagged[i])), integer(1)),
    Flags = vapply(grp$rows, function(i) .mfrm_count_flags(checks$Flagged[i]), integer(1)),
    RoundedFlags = vapply(grp$rows, function(i) .mfrm_count_flags(checks$RoundedFlagged[i]), integer(1)),
    ChangedByRounding = vapply(grp$rows, function(i) .mfrm_count_flags(checks$RoundingChanged[i]), integer(1)),
    stringsAsFactors = FALSE
  )
  if (!is.null(reference)) {
    totals$Compared <- vapply(grp$rows, function(i) sum(!is.na(checks$Agree[i])), integer(1))
    totals$Disagreements <- vapply(grp$rows, function(i) .mfrm_count_flags(!checks$Agree[i]), integer(1))
    totals$RoundedDisagreements <- vapply(grp$rows, function(i) .mfrm_count_flags(!checks$AgreeRounded[i]), integer(1))
  }
  settings <- data.frame(Model = fit$model, Method = fit$method, Basis = basis,
    RatingMin = if (is.null(fit$rating_levels)) fit$rating_min %||% NA_real_ else min(fit$rating_levels),
    RatingMax = if (is.null(fit$rating_levels)) fit$rating_max %||% NA_real_ else max(fit$rating_levels),
    StepFacet = if (!is.null(enc$step_design)) .mfrm_step_label(enc) else fit$step_facet %||% "shared",
    PersonScoring = fit$score_method %||% NA_character_, Whexact = wh,
    PluginWhexact = fit$control$whexact %||% NA,
    MaxIterations = fit$control$maxit %||% NA_integer_,
    RelativeTolerance = fit$control$reltol %||% NA_real_, Iterations = fit$iterations %||% NA_integer_,
    Converged = fit$converged, MnSqLower = bounds[1], MnSqUpper = bounds[2],
    ZSTDLimit = zstd_limit, Digits = digits, Scope = if (use_partial) "partial" else "strict")
  list(screen = screen, summary = as.data.frame(totals), checks = checks, settings = settings)
}

.mfrm_fit_reference <- function(elements, reference, metrics, person_col, person_key = "Person") {
  ids <- c("Facet", "Level")
  if (!is.data.frame(reference) || anyDuplicated(names(reference)) ||
      !all(c(ids, metrics) %in% names(reference)))
    stop("Supply reference columns Facet, Level, InfitMnSq, OutfitMnSq, InfitZSTD and OutfitZSTD.", call. = FALSE)
  ref <- as.data.frame(reference)
  for (id in ids) {
    if (!is.atomic(ref[[id]]) || !is.null(dim(ref[[id]])) || anyNA(ref[[id]]) ||
        any(!nzchar(trimws(as.character(ref[[id]])))))
      stop("Supply complete reference identifiers.", call. = FALSE)
    ref[[id]] <- .mfrm_id_labels(ref[[id]], id)
  }
  for (nm in intersect(c("ObsCount", metrics), names(ref))) {
    x <- ref[[nm]]
    if (is.logical(x) && all(is.na(x))) ref[[nm]] <- x <- as.numeric(x)
    if (!is.numeric(x) || !is.null(dim(x)) || any(is.infinite(x)))
      stop("Supply numeric reference values or NA in ", nm, ".", call. = FALSE)
    if (!endsWith(nm, "ZSTD") && any(x < 0, na.rm = TRUE))
      stop("Supply nonnegative reference values or NA in ", nm, ".", call. = FALSE)
  }
  ref$Facet[ref$Facet == person_key] <- person_col
  # Encoding the facet before combining keys keeps separators in IDs literal.
  facets <- unique(elements$Facet)
  key <- function(d) paste(match(d$Facet, facets), d$Level)
  input <- key(ref)
  target <- key(elements)
  if (anyDuplicated(input) || anyDuplicated(target))
    stop("Each facet and level must be unique in the fit and reference.", call. = FALSE)
  if (any(!input %in% target))
    stop("Unknown facet or level in reference. Match the fitted identifiers.", call. = FALSE)
  idx <- match(target, input)
  ref <- ref[idx, , drop = FALSE]
  ref$reason <- ifelse(is.na(idx), "reference_element_missing", "")
  if ("ObsCount" %in% names(ref)) {
    known <- is.finite(ref$ObsCount) & is.finite(elements$ObsCount)
    ref$reason[!is.na(idx) & !known] <- "count_unavailable"
    ref$reason[known & ref$ObsCount != elements$ObsCount] <- "count_mismatch"
  }
  ref
}

.mfrm_score_endpoints <- function(enc) {
  group <- enc$step_group0 + 1L
  low <- enc$step_cat_min[group]
  high <- enc$step_cat_max[group]
  eligible <- high - low >= 2L
  list(low = enc$score0 == low, high = enc$score0 == high,
       bottom = ifelse(eligible, enc$score0 <= low + 1L, NA),
       top = ifelse(eligible, enc$score0 >= high - 1L, NA))
}

.mfrm_screen_correlation <- function(a, b, persons, ready) {
  ok <- is.finite(a) & is.finite(b)
  if (ready && length(unique(persons[ok])) >= 3L &&
      length(unique(a[ok])) > 1L && length(unique(b[ok])) > 1L)
    stats::cor(a[ok], b[ok]) else NA_real_
}

.mfrm_score_spread <- function(score, expected, person, ready) {
  residual <- score - expected
  usable <- is.finite(residual) & is.finite(expected)
  constant <- any(usable) && length(unique(score[usable])) < 2L
  value <- if (constant) NA_real_ else .mfrm_screen_correlation(residual, expected, person, ready)
  data.frame(SDScore = stats::sd(score), ResidualExpectedCorrelation = value,
    CorrelationPersons = length(unique(person[usable])), CorrelationRows = sum(usable),
    Status = if (!ready) "review_required" else if (constant) "no_observed_score_variation" else
      if (is.finite(value)) "descriptive" else "unavailable")
}

# Explicit IDs distinguish an essay or occasion from the person who produced it.
.mfrm_rating_patterns <- function(fit, rater, criterion = NULL, unit = NULL, ready = FALSE, keep_plan = FALSE) {
  enc <- fit$encoding
  if (!is.character(rater) || length(rater) != 1L || !rater %in% enc$base_facets ||
      (!is.null(criterion) && (!is.character(criterion) || length(criterion) != 1L || !criterion %in% enc$base_facets)) ||
      (!is.null(unit) && !is.character(unit)))
    stop("Supply a rater facet name, optional criterion facet name, and optional unit column names.", call. = FALSE)
  has_crit <- !is.null(criterion)
  keys <- c(enc$person_col, unit, rater, if (has_crit) criterion)
  if (anyDuplicated(keys) || enc$score_col %in% keys || !all(keys %in% names(enc$retained_data)))
    stop("Unit columns must be distinct retained identifiers in addition to the person.", call. = FALSE)
  use <- enc$weight > 0
  dat <- as.data.frame(enc$retained_data)[use, keys, drop = FALSE]
  if (anyNA(dat) || any(vapply(dat[unit], function(x) any(!nzchar(trimws(as.character(x)))), logical(1))))
    stop("A retained rating has a missing unit identifier.", call. = FALSE)
  names(dat) <- c("person", if (length(unit)) paste0("unit", seq_along(unit)), "Level", if (has_crit) "criterion")
  dat$Score <- if (is.null(enc$rating_levels)) enc$rating_min + enc$score0[use] else
    enc$rating_levels[enc$score0[use] + 1L]
  groups <- setdiff(names(dat), c(if (has_crit) "criterion", "Score"))
  cat_grp <- .mfrm_group_indices_list(dat, c("Level", "Score"))
  categories <- data.frame(
    Level = cat_grp$keys$Level,
    Score = cat_grp$keys$Score,
    Ratings = lengths(cat_grp$rows),
    stringsAsFactors = FALSE
  )
  unit_grp <- .mfrm_group_indices_list(dat, groups)
  by_unit <- unit_grp$keys
  if (has_crit) {
    by_unit$Criteria <- vapply(unit_grp$rows, function(i) length(unique(dat$criterion[i])), integer(1))
    by_unit$Repeated <- vapply(unit_grp$rows, function(i) anyDuplicated(dat$criterion[i]) > 0L, logical(1))
    by_unit$Same <- vapply(unit_grp$rows, function(i) length(unique(dat$Score[i])) == 1L, logical(1))
  }
  ul_grp <- .mfrm_group_indices_list(by_unit, "Level")
  units <- data.frame(
    Level = ul_grp$keys$Level,
    Units = lengths(ul_grp$rows),
    MultiCriterionUnits = if (has_crit) vapply(ul_grp$rows, function(i) sum(by_unit$Criteria[i] >= 2L & !by_unit$Repeated[i]), integer(1)) else rep(NA_integer_, length(ul_grp$rows)),
    AllEqualUnits = if (has_crit) vapply(ul_grp$rows, function(i) sum(by_unit$Criteria[i] >= 2L & !by_unit$Repeated[i] & by_unit$Same[i]), integer(1)) else rep(NA_integer_, length(ul_grp$rows)),
    RepeatedCriterionUnits = if (has_crit) vapply(ul_grp$rows, function(i) sum(by_unit$Repeated[i]), integer(1)) else rep(NA_integer_, length(ul_grp$rows)),
    stringsAsFactors = FALSE
  )
  endpoints <- .mfrm_score_endpoints(enc)
  dat$low <- endpoints$low[use]
  dat$high <- endpoints$high[use]
  dat$bottom <- endpoints$bottom[use]
  dat$top <- endpoints$top[use]
  concentration <- function(low, high, bottom, top) {
    n <- sum(!is.na(top))
    lower <- sum(bottom, na.rm = TRUE)
    upper <- sum(top, na.rm = TRUE)
    data.frame(AtMinimum = sum(low), AtMaximum = sum(high), RowsWith3Plus = n,
               BottomTwo = lower, TopTwo = upper,
               BottomTwoPercent = if (n) 100 * (lower / n) else NA_real_,
               TopTwoPercent = if (n) 100 * (upper / n) else NA_real_)
  }
  rater_grp <- .mfrm_group_indices_list(dat, "Level")
  by_rater <- if (length(rater_grp$rows)) {
    cbind(
      data.frame(
        Level = rater_grp$keys$Level,
        Persons = vapply(rater_grp$rows, function(i) length(unique(dat$person[i])), integer(1)),
        RatingRows = lengths(rater_grp$rows),
        stringsAsFactors = FALSE
      ),
      do.call(rbind, lapply(rater_grp$rows, function(i) concentration(dat$low[i], dat$high[i], dat$bottom[i], dat$top[i])))
    )
  } else {
    data.frame(Level = dat$Level[0L], Persons = integer(0), RatingRows = integer(0),
               AtMinimum = integer(0), AtMaximum = integer(0), RowsWith3Plus = integer(0),
               BottomTwo = integer(0), TopTwo = integer(0), BottomTwoPercent = numeric(0),
               TopTwoPercent = numeric(0), stringsAsFactors = FALSE)
  }
  if (!has_crit) {
    return(list(categories = as.data.frame(categories), units = as.data.frame(units),
                unit_columns = c(enc$person_col, unit), by_rater = as.data.frame(by_rater),
                by_criterion = data.frame(), rater_facet = rater, criterion_facet = NULL,
                matching_columns = unique(c(enc$person_col, unit, setdiff(enc$base_facets, rater)))))
  }
  dat$expected <- if (ready) as.numeric(stats::fitted(fit, type = "response"))[use] else NA_real_
  pat_grp <- .mfrm_group_indices_list(dat, c("Level", "criterion"))
  patterns <- if (length(pat_grp$rows)) {
    cbind(
      data.frame(
        Level = pat_grp$keys$Level,
        Criterion = pat_grp$keys$criterion,
        Persons = vapply(pat_grp$rows, function(i) length(unique(dat$person[i])), integer(1)),
        RatingRows = lengths(pat_grp$rows),
        stringsAsFactors = FALSE
      ),
      do.call(rbind, lapply(pat_grp$rows, function(i) concentration(dat$low[i], dat$high[i], dat$bottom[i], dat$top[i]))),
      do.call(rbind, lapply(pat_grp$rows, function(i) .mfrm_score_spread(dat$Score[i], dat$expected[i], dat$person[i], ready)))
    )
  } else {
    data.frame(Level = dat$Level[0L], Criterion = dat$criterion[0L], Persons = integer(0),
               RatingRows = integer(0), AtMinimum = integer(0), AtMaximum = integer(0),
               RowsWith3Plus = integer(0), BottomTwo = integer(0), TopTwo = integer(0),
               BottomTwoPercent = numeric(0), TopTwoPercent = numeric(0), SDScore = numeric(0),
               ResidualExpectedCorrelation = numeric(0), CorrelationPersons = integer(0),
               CorrelationRows = integer(0), Status = character(0), stringsAsFactors = FALSE)
  }
  plan <- .mfrm_pair_design(enc, rater, criterion, unit)
  z <- if (ready) stats::residuals(fit, type = "pearson") else rep(NA_real_, length(enc$score0))
  paired <- .mfrm_paired_residuals(plan, z, enc$score0, ready)
  if (keep_plan) paired$plan <- plan
  c(list(categories = as.data.frame(categories), units = as.data.frame(units),
         unit_columns = c(enc$person_col, unit), by_rater = as.data.frame(by_rater),
         by_criterion = as.data.frame(patterns),
         rater_facet = rater, criterion_facet = criterion,
         matching_columns = unique(c(enc$person_col, unit, setdiff(enc$base_facets, c(rater, criterion))))),
    paired)
}
