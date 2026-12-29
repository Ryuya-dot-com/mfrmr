# Assignment and second reading are separate decisions. Never infer the rule from scores.
.mfrm_selection <- function(enc, rater, response, selection) {
  opts <- c("assignment", "sharing", "ledger", "probability")
  if (!is.list(selection) || is.data.frame(selection) || !length(selection) ||
      is.null(names(selection)) || anyDuplicated(names(selection)) ||
      !all(names(selection) %in% opts))
    stop("Supply selection as a named list with assignment, sharing, ledger or probability.", call. = FALSE)
  rule <- function(x, choices) {
    if (is.null(x)) return("unknown")
    if (!is.character(x) || length(x) != 1L || !is.null(dim(x)) || !x %in% choices)
      stop("Choose a selection rule from: ", paste(choices, collapse = ", "), ".", call. = FALSE)
    x
  }
  pre <- c("random", "background", "unknown")
  assignment <- rule(selection$assignment, pre)
  sharing <- rule(selection$sharing, c(pre, "score", "quota"))
  ledger <- selection$ledger
  q <- selection$probability
  if (!is.null(q) && sharing != "score")
    stop("Use probability only with sharing = 'score'. A quota is a joint rule.", call. = FALSE)
  person <- enc$person_col
  score <- enc$score_col
  trait <- setdiff(enc$base_facets, rater)
  d <- enc$retained_data
  if (length(trait) > 1L || (!is.null(response) &&
      (length(response) != 1L || !response %in% names(d) || response %in% c(enc$base_facets, score))))
    stop("Use one response per person and at most one criterion facet for selection.", call. = FALSE)
  ids <- unique(c(person, response, rater, trait))
  if (!is.null(ledger)) {
    if (!is.data.frame(ledger) || !nrow(ledger) || anyDuplicated(names(ledger)) ||
        "Selected" %in% c(ids, score) || !all(c(ids, score, "Selected") %in% names(ledger)) ||
        !is.logical(ledger$Selected) || !is.null(dim(ledger$Selected)))
      stop("The ledger needs original rating columns plus a logical Selected column for all candidates.", call. = FALSE)
    ledger <- .mfrm_normalize_ids(ledger, ids)$data
    if (anyNA(ledger[ids])) stop("Supply complete ledger IDs.", call. = FALSE)
  }
  labels <- function(col) c(as.character(d[[col]]), if (!is.null(ledger)) as.character(ledger[[col]]))
  who <- labels(person)
  people <- .mfrm_sort_radix(unique(who))
  n <- length(people)
  pi <- match(who, people)
  if (!is.null(response)) {
    work <- trimws(labels(response))
    if (anyNA(work) || any(!nzchar(work)) || any(work != work[match(who, who)]))
      stop("For selection, match a single response within each person.", call. = FALSE)
  }
  judges <- .mfrm_sort_radix(unique(labels(rater)))
  if (length(judges) > 2L) stop("Use at most two raters for selection.", call. = FALSE)
  ri <- match(labels(rater), judges)
  ci <- if (length(trait)) match(labels(trait), unique(labels(trait))) else rep.int(1L, length(pi))
  k <- max(ci)
  cell <- pi + n * (ci - 1L)
  obs <- seq_len(enc$n_obs)
  pos <- cell + n * k * (ri - 1L)
  if (anyDuplicated(pos[obs]))
    stop("Resolve repeated readings before checking selection. Row order cannot identify first scores.", call. = FALSE)
  y <- matrix(NA_real_, n * k, 2L)
  y[pos[obs]] <- enc$score0
  totals <- cbind(rowSums(matrix(y[,1], n)), rowSums(matrix(y[,2], n)))
  count <- rowSums(matrix(!is.na(y), n))
  span <- k * (enc$n_cat - 1)
  grades <- .mfrm_rating_values(enc)
  # The path calculation conditions on ordinal totals. A first total must
  # therefore have a unique interpretation on both scales.
  if (k > 1L && !is.null(enc$rating_levels) && !is.finite(.mfrm_grade_step(grades)))
    stop("Selection by total across criteria requires equally spaced rating_levels.", call. = FALSE)
  totals_map <- if (k == 1L) grades else seq(k * min(grades), k * max(grades), length.out = span + 1L)
  grade_total <- function(x) totals_map[x + 1L]
  if (!is.null(q) && (!is.numeric(q) || is.object(q) || !is.null(dim(q)) ||
      length(q) != span + 1 || any(!is.finite(q) | q < 0 | q > 1) ||
      (!is.null(names(q)) && !identical(names(q), as.character(totals_map)))))
    stop("Supply one probability in [0,1] per possible first total, in increasing order.", call. = FALSE)
  # A contrast may supply an additional ledger, but cannot overwrite a
  # previously recorded decision rule or swap the initial and later judges.
  prior <- enc[["rating_records"]]
  known <- isTRUE(prior$sharing %in% c("score", "quota", "random"))
  if ((!is.null(prior$rater) && prior$rater != rater) ||
      (known && sharing != prior$sharing) || (!is.null(q) && !is.null(prior$cutoff) &&
      any(q != .mfrm_cutoff_selected(totals_map, prior$cutoff))))
    stop(errorCondition("Contrast withheld. Reconcile selection with the rule in rating_records.",
                        class = "mfrm_selection_withheld"))
  if (known && is.null(q) && !is.null(prior$cutoff))
    q <- as.numeric(.mfrm_cutoff_selected(totals_map, prior$cutoff))
  records <- data.frame(Person = people, Ratings = count, Shared = count == 2 * k)
  records$Incomplete <- rowSums(!is.na(totals)) * k != count | count == 0
  unexplained <- records$Incomplete
  planned <- !is.null(prior$plan)
  random_loss <- planned && identical(prior$missing, "random")
  history <- if (sharing %in% c("score", "quota")) "unverified" else "not_supplied"
  first <- initial <- selected <- by_total <- NULL
  if (!is.null(ledger)) {
    rows <- seq_len(nrow(ledger)) + enc$n_obs
    p <- pi[rows]
    yes <- tabulate(p[which(ledger$Selected)], n)
    no <- tabulate(p[which(!ledger$Selected)], n)
    if (anyDuplicated(cell[rows]) || any(ri[rows] != ri[rows][match(p, p)]) ||
        any(yes > 0L & no > 0L))
      stop("Supply one first rater and one decision per person, with one row per criterion.", call. = FALSE)
    first <- ri[rows][match(seq_len(n), p)]
    selected <- yes == k
    selected[yes + no != k] <- NA
    raw <- if (is.null(enc$rating_levels)) .mfrm_score_values(ledger[[score]]) - enc$rating_min else
      .mfrm_rating_codes(ledger[[score]], grades)
    if (any(!is.na(raw) & (!is.finite(raw) | raw != floor(raw) | raw < 0 | raw >= enc$n_cat)))
      stop("Original ledger scores must respect the declared rating scale.", call. = FALSE)
    original <- matrix(NA_real_, n, k)
    original[cell[rows]] <- raw
    initial <- rowSums(original)
    records$First <- judges[first]
    records$InitialTotal <- grade_total(initial)
    records$Selected <- selected
    if (planned) {
      # A decision adds an assignment, not necessarily a retained mark.
      # Reconstruct both raters' assignments from the first-mark ledger.
      keys <- c(person, rater, trait)
      roster <- .mfrm_roster_labels(ledger, keys)
      extra <- which(ledger$Selected)
      roster <- roster[c(seq_len(nrow(ledger)), extra), , drop = FALSE]
      roster[[rater]] <- c(judges[ri[rows]], judges[3L - ri[rows[extra]]])
      if (!"Initial" %in% keys) roster$Initial <- seq_len(nrow(roster)) <= nrow(ledger)
      roster$Selected <- c(ledger$Selected, ledger$Selected[extra])
      if (!.mfrm_same_roster(prior$plan, roster, keys))
        stop(errorCondition("Contrast withheld. Reconcile initial raters and decisions with rating_records.",
                            class = "mfrm_selection_withheld"))
    }
    # Keep the denominator for each recorded first total, including zero selections.
    totals_seen <- sort(unique(initial[!is.na(initial)]))
    bin <- match(initial, totals_seen)
    by_total <- data.frame(InitialTotal = grade_total(totals_seen),
      Candidates = tabulate(bin, length(totals_seen)),
      Decisions = tabulate(bin[!is.na(selected)], length(totals_seen)),
      Selected = tabulate(bin[which(selected)], length(totals_seen)))
    if (!is.null(q)) by_total$Probability <- unname(q[totals_seen + 1])
    records$MissingOriginal <- is.na(initial) | is.na(selected)
    # A changed pair of marks can have the same total.
    lost <- is.na(y[pos[rows]]) | (!is.na(raw) & raw != y[pos[rows]])
    records$LostOrChanged <- tabulate(p[lost], n) > 0
    additional <- tabulate(pi[obs][which(ri[obs] != first[pi[obs]])], n)
    records$DecisionMismatch <- !is.na(selected) & (additional > 0L & !selected |
      (!planned & selected & additional != k))
    if (planned) {
      records$AdditionalMissing <- pmax(0L, k * selected - additional)
      # A random loss after selection can be ignored for observed-data
      # MML only when all original marks and decisions were reconciled.
      gaps <- !is.na(selected) & records$AdditionalMissing > 0L
      explained <- random_loss & gaps & !records$MissingOriginal & !records$LostOrChanged
      unexplained <- (unexplained | gaps) & !explained
    }
    records$RuleMismatch <- FALSE
    if (!is.null(q)) {
      chance <- q[initial + 1]
      records$RuleMismatch <- !is.na(chance) & !is.na(selected) &
        ((selected & chance == 0) | (!selected & chance == 1))
    }
    if (sharing == "quota" && !anyNA(c(initial, selected)) && any(selected) && any(!selected))
      records$RuleMismatch <- ifelse(selected, initial < max(initial[!selected]), initial > min(initial[selected]))
    history <- if (any(records$MissingOriginal | records$LostOrChanged | records$DecisionMismatch |
                       records$RuleMismatch)) "inconsistent" else "matched"
  }
  # Explicit NA scores and absent rows have the same likelihood. Never
  # extend that exception to an omitted ID, zero weight or unexplained row.
  if (length(enc$omitted_rows)) {
    events <- enc$row_events
    lost <- events[!events$Retained & events$Reason != "trimmed_id", , drop = FALSE]
    if (!random_loss || nrow(prior$plan) - enc$n_obs < length(enc$omitted_rows) ||
        !setequal(lost$InputRow, enc$omitted_rows) || !all(lost$Column == score &
        lost$Reason %in% c("missing_code", "missing_score"))) history <- "inconsistent"
  }
  if (any(unexplained)) history <- "inconsistent"
  screen <- .mfrm_selection_screen(matrix(grade_total(totals), n), grade_total(initial), selected, first, history)
  # A quota covering every candidate cannot change the conditional denominator.
  constant <- length(unique(q)) == 1L || (sharing == "quota" && all(selected))
  effective <- if (history == "matched" && constant) "random" else sharing
  path <- .mfrm_selection_path(totals, span, effective, history, q, first, k)
  methods <- .mfrm_selection_methods(assignment, effective, history, path, length(judges))
  list(assignment = assignment, sharing = sharing, raters = judges, history = history,
       overview = data.frame(Persons = n, Shared = sum(records$Shared), Ratings = enc$n_obs,
                             Omitted = length(enc$omitted_rows)),
       records = records, by_total = by_total, probability = q, screen = screen, path = path, methods = methods)
}

# Each person enters once. The shared gap is paired within person.
.mfrm_selection_screen <- function(y, initial, selected, first, history) {
  kind <- "single_minus_shared_gap"
  groups <- list(y[is.na(y[,2]),1], -y[is.na(y[,1]),2], (y[,2] - y[,1])[stats::complete.cases(y)])
  if (!is.null(first) && length(unique(first)) == 1L) {
    kind <- "selected_minus_unselected"
    groups <- list(initial[selected], -initial[!selected])
  }
  out <- data.frame(Comparison = kind, Difference = NA_real_, SE = NA_real_,
                    P = NA_real_, Flag = NA)
  if (history == "inconsistent" || any(lengths(groups) == 0L)) return(out)
  if (!is.null(first) && length(unique(first)) != 1L) {
    out$Comparison <- "mixed_first_raters"
    return(out)
  }
  out$Difference <- sum(vapply(groups, mean, 0))
  if (any(lengths(groups) < 2L)) return(out)
  v <- vapply(groups, stats::var, 0) / lengths(groups)
  if (sum(v) == 0) return(out)
  out$SE <- sqrt(sum(v))
  df <- sum(v)^2 / sum(v^2 / (lengths(groups) - 1))
  out$P <- 2 * stats::pt(-abs(out$Difference) / out$SE, df)
  out$Flag <- out$P < .05
  out
}

.mfrm_selection_path <- function(y, span, sharing, history, q, first, k) {
  both <- stats::complete.cases(y)
  s <- rowSums(y[both, , drop = FALSE])
  result <- function(status, mobile = NA_integer_, boundary = NA)
    data.frame(Status = status, Shared = length(s), Mobile = mobile, Boundary = boundary)
  if (history == "inconsistent") return(result("check_records"))
  if (!length(s)) return(result("no_shared", 0L))
  if (sharing == "quota") return(result("joint_quota"))
  if (sharing == "unknown" || (sharing == "score" && (is.null(q) || history != "matched")))
    return(result("unknown_path"))
  low <- pmax(0, s - span)
  high <- pmin(s, span)
  if (is.null(q) || all(q > 0)) {
    exchange <- any(low < high)
  } else {
    # Swapping scores on the same criteria preserves every criterion and step count.
    # One feasible unequal swap certifies the contrast even with free thresholds.
    allowed <- which(q > 0) - 1L
    bounds <- vapply(unique(s), function(t) {
      a <- allowed[t - allowed >= 0 & t - allowed <= span]
      # A swap over h criteria can change u to v while both unswapped
      # subtotals remain in [0, span - capacity].
      swap <- any((t - a) %in% allowed & 2 * a != t)
      if (!swap && k > 1L && length(a) > 1L) {
        u <- a[-length(a)]
        v <- a[-1L]
        for (capacity in seq_len(k - 1L) * (span / k)) {
          lower <- pmax(0, u - (span - capacity), t - v - (span - capacity))
          upper <- pmin(capacity - (v - u), u, t - v)
          if (any(lower <= upper)) {
            swap <- TRUE
            break
          }
        }
      }
      c(min(a), max(a), swap)
    }, numeric(3))
    exchange <- any(bounds[3,] > 0)
    low <- bounds[1, match(s, unique(s))]
    high <- bounds[2, match(s, unique(s))]
    second <- first[both] == 2L
    tmp <- low[second]
    low[second] <- s[second] - high[second]
    high[second] <- s[second] - tmp
  }
  mobile <- sum(low < high)
  if (!mobile) return(result("fixed_given_total", 0L))
  endpoint <- all(y[both, 1] == low) || all(y[both, 1] == high)
  result(if (exchange) "identified" else "unresolved", mobile, endpoint)
}

.mfrm_selection_methods <- function(assignment, sharing, history, path, nr) {
  methods <- data.frame(Method = c("MML", "CML", "JML"), Status = c("candidate", "candidate", "review"),
    Reason = c("Check the ability distribution, variance and measurement model.",
               "Use informative shared totals for severity. CML does not estimate population variance.",
               "Short panels can bias joint estimates. Penalization does not model selection."))
  if (nr < 2L || history == "inconsistent") {
    methods$Status <- "withhold"
    methods$Reason <- if (history == "inconsistent")
      "Reconcile omitted rows, original marks, selection decisions and actual assignments. Inspect records." else
      "A second rater is missing. Collect linked ratings."
    return(methods)
  }
  if (assignment == "unknown" || sharing == "unknown") {
    methods$Status[1:2] <- "review"
    methods$Reason[1:2] <- c("Recover the assignment and sharing rules before assuming a common population.",
                             "Check whether scores changed the conditional denominator.")
  }
  if (assignment == "background" || sharing == "background") {
    methods$Status[1] <- "review"
    methods$Reason[1] <- "Check selection into single and shared groups. Compare a justified population model using pre-rating predictors."
  }
  if (sharing %in% c("score", "quota")) {
    methods$Status[2] <- "withhold"
    methods$Reason[2] <- if (sharing == "quota")
      "A fixed top quota couples candidates. Ordinary CML omits the joint selection rule." else
      "Ordinary CML omits first-score selection from its conditional denominator."
    if (history != "matched") {
      methods$Status[1] <- "withhold"
      methods$Reason[1] <- "Recover all original first marks, including unselected candidates, and verify the rule."
    } else {
      methods$Reason[1] <- paste(methods$Reason[1],
        "Use every first mark. Selection must depend only on recorded history with distinct parameters. Check reading order effects.")
    }
  }
  if (path$Status == "no_shared") {
    if (methods$Status[1] != "withhold") methods$Status[1] <- "review"
    methods$Reason[1] <- paste("Without shared work the comparison relies on population assumptions.", methods$Reason[1])
    methods$Status[2:3] <- "withhold"
    methods$Reason[2:3] <- "No shared persons link the raters. Obtain independent links."
  } else if (path$Status == "fixed_given_total" || isTRUE(path$Boundary)) {
    methods$Status[2] <- "withhold"
    methods$Reason[2] <- if (path$Status == "fixed_given_total")
      "The first total cannot vary at fixed person totals on this path. No conditional severity information remains." else
      "All informative allocations reach the same conditional endpoint. Check for separation."
  }
  methods
}

.mfrm_print_selection <- function(z) {
  cat(sprintf("Rater assignment: %s | Sharing: %s | First marks: %s\n",
              z$assignment, z$sharing, z$history))
  cat("Conditional path:", z$path$Status, "| Shared:", z$path$Shared, "\n")
  if (z$history == "inconsistent" && !is.null(z$records$LostOrChanged))
    cat(sprintf("Missing originals or decisions: %d | Lost or changed: %d | Decision or rule mismatch: %d\n",
                sum(z$records$MissingOriginal), sum(z$records$LostOrChanged),
                sum(z$records$DecisionMismatch | z$records$RuleMismatch)))
  if (isTRUE(z$screen$Flag))
    cat("Score imbalance warrants review. It does not identify the assignment rule.\n")
  for (i in seq_len(nrow(z$methods))) {
    m <- z$methods[i, ]
    cat(strwrap(paste(m$Method, m$Status, "-", m$Reason)), sep = "\n")
  }
}

# Rebuild the audit on the actual retained rows. An audit from another fit
# cannot establish that this contrast uses the same first readings.
.mfrm_contrast_selection <- function(fit, facet, response, selection) {
  e <- fit$encoding
  if (!fit$model %in% c("RSM", "PCM") || !fit$method %in% c("CML", "MML", "JML") ||
      !identical(e$rating_range_source, "declared") || length(e$facet_levels[[facet]]) != 2L ||
      !is.null(e$person_anchor) || any(unlist(e$anchor_fixed) != 0L) ||
      length(e$group_anchor_meta) || any(e$facet_dummy != 0L) ||
      length(e$explanatory_meta) || length(e$interaction_meta) ||
      !is.null(e$category_support) || !is.null(fit$step_formula) || facet %in% e$step_facet ||
      any(e$weight != 1))
    stop("For selection use two raters, a declared common scale, unit weights and an unanchored additive RSM or criterion PCM.", call. = FALSE)
  advice <- .mfrm_selection(e, facet, response, selection)$methods
  a <- advice[advice$Method == fit$method, ]
  if (a$Status == "withhold")
    stop(errorCondition(paste("Contrast withheld.", a$Reason), class = "mfrm_selection_withheld"))
  if (a$Status == "review")
    warning("Review assignment before interpreting the contrast. ", a$Reason, call. = FALSE)
  a
}

.mfrm_cutoff_selected <- function(total, cutoff) {
  total <= cutoff + 8 * .Machine$double.eps * pmax(1, abs(total), abs(cutoff))
}

# Selection changes the conditional likelihood shared by all free parameters.
# A cutoff outside the possible first-score range cannot select by score.
.mfrm_cml_selection_reason <- function(fit) {
  records <- fit$encoding[["rating_records"]]
  if (!isTRUE(records$sharing %in% c("score", "quota"))) return(character())
  review <- fit$person_intervals
  by <- review$by_person
  hold <- paste0("cml_", records$sharing, "_selection")
  if (!length(setdiff(review$hold_codes, "local_dependence")) &&
      length(by$InitialPlanned) && all(by$InitialPlanned > 0L)) {
    if (records$sharing == "quota") {
      if (all(by$Selected) || !any(by$Selected)) hold <- character()
    } else if (!is.null(records$cutoff)) {
      grades <- .mfrm_rating_values(fit$encoding)
      selected <- function(x) .mfrm_cutoff_selected(x, records$cutoff)
      if (all(selected(by$InitialPlanned * min(grades)) == selected(by$InitialPlanned * max(grades))))
        hold <- character()
    }
  }
  hold
}

# The ordinary observed-data likelihood does not correct informative loss.
# A verified complete roster rules out actual loss on that roster. A halo
# declaration alone is handled separately by the person precision checks.
.mfrm_observation_codes <- c("initial_ratings_unavailable", "initial_rater_ambiguous",
  "selection_history_conflict", "selection_rule_conflict", "unplanned_ratings",
  "missing_record_conflict")

.mfrm_observation_hold <- function(fit) {
  enc <- fit[["encoding"]]
  rec <- enc[["rating_records"]]
  audit <- fit[["person_intervals"]]
  codes <- audit[["hold_codes"]] %||% enc[["rating_record_hold"]]
  if ("score_dependent_missing" %in% codes || identical(rec$missing, "score")) {
    complete <- isTRUE(nrow(rec$plan) == enc$n_obs) && isTRUE(audit$omitted_rows == 0L) &&
      isTRUE(nrow(audit$missing_cells) == 0L) && isTRUE(nrow(audit$unexpected_cells) == 0L)
    if (!complete) return("score_dependent_missing")
  }
  if (isTRUE(rec$sharing %in% c("score", "quota"))) {
    issue <- intersect(.mfrm_observation_codes, codes)
    if (length(issue)) return(issue[1L])
    # With known gaps and no first-mark flags, loss of a triggering
    # observation cannot be ruled out. A gap-free roster is different.
    if ("selection_history_unverified" %in% codes && is.null(audit$by_person$InitialObserved) &&
        (isTRUE(nrow(audit$missing_cells) > 0L) || isTRUE(audit$omitted_rows > 0L)))
      return("selection_history_unverified")
  }
  character()
}

.mfrm_calibration_hold <- function(fit) {
  enc <- fit[["encoding"]]
  c(enc[["observation_hold"]], enc[["cml_selection_hold"]]) %||% character()
}

.mfrm_store_selection_hold <- function(fit) {
  review <- fit$person_intervals
  if (identical(fit$method, "CML") &&
      isTRUE(fit$encoding[["rating_records"]]$sharing %in% c("score", "quota")))
    fit$encoding$cml_selection_hold <- .mfrm_cml_selection_reason(fit)
  cause <- .mfrm_observation_hold(fit)
  if (length(cause)) fit$encoding$observation_hold <- cause
  hold <- .mfrm_calibration_hold(fit)
  if (!length(hold)) {
    if ("local_dependence" %in% review$hold_codes) return(.mfrm_mask_precision(fit))
    return(fit)
  }
  fit <- .mfrm_refresh_inference(fit)
  fit$local_readiness <- fit$readiness$local
  fit$facets$ElementStatus <- fit$local_readiness$facets$ElementStatus
  review$identification$calibration <- fit$readiness$status
  review$identification$calibration_reasons <- fit$readiness$reason_codes
  review$status <- "withheld"
  review$reason_codes <- union(review$reason_codes, hold)
  review$hold_codes <- union(review$hold_codes, hold)
  review$checks <- rbind(review$checks[!review$checks$Reason %in% hold, , drop = FALSE],
    data.frame(Status = "withheld", Reason = hold, Action = unname(vapply(hold, .mfrm_review_action, ""))))
  review$by_person$IntervalStatus <- "withheld"
  review$by_person$InferenceReason <- paste(review$reason_codes, collapse = "; ")
  fit$person_intervals <- review
  .mfrm_mask_precision(fit)
}

.mfrm_mask_precision <- function(fit) {
  mask_precision <- function(tab) {
    cols <- intersect(c("ModelSE", "RealSE", "SandwichSE", "ShrunkSE", "TransitionSE"), names(tab))
    if (length(cols)) tab[cols] <- NA_real_
    tab
  }
  if (NROW(fit$interactions)) fit$interactions[c("z", "pValue")] <- NA_real_
  for (part in c("facets", "steps", "slopes", "explanatory", "interactions"))
    if (!is.null(fit[[part]])) fit[[part]] <- mask_precision(fit[[part]])
  if (!is.null(fit$population$table)) fit$population$table <- mask_precision(fit$population$table)
  # Keep information for numerical diagnostics. Neither inverse information
  # nor sandwich covariance repairs a misspecified response or retention model.
  mask <- function(v) { v[] <- NA_real_; v }
  for (nm in grep("covariance_(model|sandwich)$", names(fit), value = TRUE)) {
    v <- fit[[nm]]
    if (length(v)) fit[[nm]] <- if (is.list(v)) lapply(v, mask) else mask(v)
  }
  fit
}
