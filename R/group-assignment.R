# Conditional locations only. For the fixed pair and its one conversation,
# the predictor is theta + shared * eta - rater - criterion. Each criterion
# belongs to one task. Task locations are included in criterion locations.
.mfrm_ga_locations <- function(d, roster, assigned = d$Rater) {
  people <- unique(roster$Person)
  groups <- unique(roster$Group)
  raters <- union(roster$Rater, assigned)
  items <- unique(roster$Criterion)
  nr <- length(raters)
  width <- nr + length(items)
  # Two centering constraints and one criterion origin.
  columns <- length(people) + length(groups) + width - 3L
  out <- list(columns = columns, rank = NA_integer_, reason = NA_character_,
              persons = data.frame(Person = people, Individual = NA_integer_, Conversation = NA_integer_),
              groups = data.frame(Group = groups, Block = NA_integer_),
              raters = data.frame(Rater = raters, Block = NA_integer_))
  n <- nrow(d)
  if (!n) {
    out$rank <- 0L
    out$persons$Individual <- out$persons$Conversation <- seq_along(people)
    out$groups$Block <- seq_along(groups)
    out$raters$Block <- seq_along(raters)
    return(out)
  }
  # Same storage guard as the dense assignment rank check. Avoid a matrix
  # with a column for every person or a row for every possible comparison.
  if (as.double(max(n, width, length(groups))) * width > 8e6) {
    out$reason <- "The reduced design exceeds the dense QR size limit."
    return(out)
  }
  person <- match(d$Person, people)
  shared <- d$Task == "shared"
  z <- matrix(0, n, width)
  z[cbind(seq_len(n), match(d$Rater, raters))] <- 1
  z[cbind(seq_len(n), nr + match(d$Criterion, items))] <- 1

  # In a null direction, rater + criterion is constant within person-task.
  # Its shared minus individual difference must be common to both partners.
  cell <- 2L * person - shared
  first <- !duplicated(cell)
  repeats <- which(!first)
  constraints <- z[repeats, , drop = FALSE] - z[match(cell[repeats], cell), , drop = FALSE]
  a <- which(first & shared & person %in% person[!shared])
  b <- match(2L * person[a], cell)
  delta <- z[a, , drop = FALSE] - z[b, , drop = FALSE]
  pair <- d$Group[a]
  other <- which(duplicated(pair))
  constraints <- rbind(constraints, delta[other, , drop = FALSE] -
                         delta[match(pair[other], pair), , drop = FALSE])
  anchor <- match(groups, pair)
  linked <- !is.na(anchor)
  r <- 0L
  if (nrow(constraints)) {
    q <- qr(t(constraints), tol = 1e-10)
    r <- q$rank
    kernel <- qr.Q(q, complete = TRUE)[, seq.int(r + 1L, width), drop = FALSE]
  } else kernel <- diag(width)
  # One pivot per observed person, one per group with a within-person link.
  out$rank <- length(unique(person)) + sum(linked) + r
  out$raters$Block <- .mfrm_ga_blocks(kernel[seq_len(nr), , drop = FALSE])
  out$groups$Block <- seq_along(groups)
  eta <- matrix(0, length(groups), ncol(kernel))
  if (any(linked)) {
    signatures <- delta[anchor[linked], , drop = FALSE] %*% kernel
    eta[linked, ] <- signatures
    out$groups$Block[linked] <- which(linked)[.mfrm_ga_blocks(signatures)]
  }
  # A person's first row identifies either theta or theta + eta. A missing
  # link leaves a free group offset, which cancels only within that group.
  index <- match(people, d$Person)
  seen <- which(!is.na(index))
  rows <- index[seen]
  g <- match(d$Group[rows], groups)
  base <- z[rows, , drop = FALSE] %*% kernel
  for (target in c("Individual", "Conversation")) {
    weight <- as.integer(target == "Conversation") - as.integer(shared[rows])
    keys <- base + weight * eta[g, , drop = FALSE]
    strata <- ifelse(linked[g], 0L, weight * g)
    block <- seq_along(people)
    block[seen] <- seen[.mfrm_ga_blocks(keys, strata)]
    out$persons[[target]] <- block
  }
  out
}

# Two levels can be compared exactly when every null direction moves them
# together. A block labels the comparable set, with no ordering or scores.
.mfrm_ga_blocks <- function(x, strata = integer(nrow(x))) {
  # Refine blocks one coordinate at a time, even for many isolated raters.
  block <- match(strata, strata)
  for (j in seq_len(ncol(x))) {
    i <- .mfrm_order_radix(block, x[, j])
    separate <- diff(block[i]) != 0L | diff(x[i, j]) > 1e-9
    block[i] <- cumsum(c(TRUE, separate))
    if (all(separate)) break
  }
  match(block, block)
}

.mfrm_ga_roster <- function(x, source, gaps = character()) {
  keys <- c("RatingID", "Person", "Group", "Activity", "Task", "Criterion", "Rater")
  if (!is.data.frame(x) || anyDuplicated(names(x)) || !all(keys %in% names(x)))
    stop(source, " needs distinct columns for ", paste(keys, collapse = ", "), ".")
  x <- as.data.frame(x)[keys]
  for (key in keys) {
    id <- x[[key]]
    label <- .mfrm_change_column(x, key)
    if ((is.numeric(id) && any(!is.finite(id))) || anyDuplicated(label[!duplicated(id)]))
      stop("Check invalid or indistinguishable identifiers in ", source, " column ", key, ".")
    x[[key]] <- label
  }
  for (key in list("RatingID", c("Person", "Criterion", "Rater"))) {
    # A retained gap still needs a unique ID but occupies no rating cell.
    rows <- seq_len(nrow(x))
    if (length(key) > 1L && length(gaps)) rows <- rows[!x$RatingID %in% gaps]
    i <- anyDuplicated(x[rows, key, drop = FALSE])
    if (i) stop("Duplicate ", paste(key, collapse = "/"), " in ", source, " at row ", rows[i],
                " (", x$RatingID[rows[i]], "). Check the original rating records.")
  }
  x
}

# Keep the planned universe when people, groups, criteria or raters vanish.
# Explicit Expected = FALSE rows are intentional gaps in the schedule.
.mfrm_ga_assignment <- function(plan, observed = NULL, rating_max = NULL, rating_min = NULL) {
  if (!is.null(observed) && (is.null(rating_min) || is.null(rating_max)))
    stop("Set both rating_min and rating_max to the declared rubric bounds when supplying observed ratings.", call. = FALSE)
  if (!is.null(rating_min) && !is.null(rating_max) && rating_max <= rating_min)
    stop("rating_max must be greater than rating_min.", call. = FALSE)
  roster <- .mfrm_ga_roster(plan, "the schedule")
  expected <- if ("Expected" %in% names(plan)) plan[["Expected"]] else rep(TRUE, nrow(roster))
  if (!is.logical(expected) || !is.null(dim(expected)) || anyNA(expected))
    stop("Use TRUE for scheduled ratings and FALSE for planned gaps.")
  if (!setequal(roster$Task, c("individual", "shared")))
    stop("Label the two tasks 'individual' and 'shared'.")
  shared <- roster$Task == "shared"
  if (any(roster$Task != roster$Task[match(roster$Criterion, roster$Criterion)]))
    stop("Give each task its own criterion identifiers.")
  members <- unique(roster[c("Group", "Person")])
  if (anyDuplicated(members$Person) || any(table(members$Group) != 2L))
    stop("List exactly two people per scheduled pair and one pair per person.")
  activity <- ifelse(shared, match(roster$Group, members$Group),
                     nrow(members) + match(roster$Person, members$Person))
  if (any(roster$Activity != roster$Activity[match(activity, activity)]))
    stop("Check the activity identifiers. Use one individual activity per person and one conversation per pair.")
  first <- match(members$Group, members$Group)
  last <- nrow(members) + 1L - match(members$Group, rev(members$Group))
  members$Partner <- members$Person[ifelse(duplicated(members$Group), first, last)]
  records <- roster
  records$PlanRow <- seq_len(nrow(roster))
  records$Status <- ifelse(expected, "scheduled", "planned_gap")
  planned <- .mfrm_ga_coverage(roster[expected, ], roster, members)
  if (is.null(observed))
    return(list(records = records, planned = planned, rating_min = rating_min, rating_max = rating_max))

  actual <- .mfrm_ga_roster(observed, "the rating records", gaps = roster$RatingID[!expected])
  key <- match(actual$RatingID, roster$RatingID)
  bad <- is.na(key)
  for (field in setdiff(names(roster), c("RatingID", "Rater")))
    bad <- bad | actual[[field]] != roster[[field]][key]
  if (any(bad)) stop("Check the schedule and identity of rating ", actual$RatingID[which(bad)[1L]],
                     ". It does not match a scheduled assignment.")
  y <- observed[["Score"]]
  if (is.logical(y) && !is.object(y) && is.null(dim(y)) && all(is.na(y))) y <- as.numeric(y)
  if (!is.numeric(y) || is.object(y) || !is.null(dim(y)))
    stop("Use a plain numeric Score column with NA for missing ratings.")
  invalid <- is.nan(y) | (!is.na(y) & (!is.finite(y) | y < rating_min | y > rating_max | y != floor(y)))
  if (any(invalid)) stop("Check the score for rating ", actual$RatingID[which(invalid)[1L]],
                         ". Use integer categories from ", rating_min, " to ", rating_max, ".")
  extra <- !expected[key] & !is.na(y)
  if (any(extra)) stop("Rating ", actual$RatingID[which(extra)[1L]],
                       " has a score in a planned gap. Confirm the schedule before including it.")
  actual$Score <- y
  records$ObservedRow <- match(roster$RatingID, actual$RatingID)
  records$ActualRater <- actual$Rater[records$ObservedRow]
  records$ActualRater[!expected] <- NA_character_
  records$Status[expected] <- "missing_record"
  records$Status[key] <- ifelse(!expected[key], "planned_gap", ifelse(is.na(y), "missing_score", "rated"))
  records$Reassigned <- expected & !is.na(records$ObservedRow) & records$ActualRater != records$Rater
  # Assigned substitutes stay in the denominator. Only scores supply links.
  assigned <- records$ActualRater[!is.na(records$ActualRater)]
  rated <- actual[!is.na(y), ]
  coverage <- .mfrm_ga_coverage(rated, roster, members, c(rating_min, rating_max), assigned)
  categories <- unique(rated[c("Criterion", "Score")])
  categories$Ratings <- vapply(seq_len(nrow(categories)), function(i)
    sum(rated$Criterion == categories$Criterion[i] & rated$Score == categories$Score[i]), 0L)
  coverage$categories <- categories
  coverage$distinct_scores <- length(unique(rated$Score))
  review <- c(
    if (coverage$rotation$Separation == "Detected")
      paste("Separation in switched pairs. Withhold the severity comparison.\n",
            "One rater gave only minimum conversation scores in these pairs, the other only maxima.\n",
            "Verify the forms, rater IDs and scale limits. If correct, seek independent cross-ratings.",
            sep = ""),
    coverage$review,
    if (any(records$Status == "missing_record"))
      "Match missing rating IDs to the attendance sheet and original score forms.",
    if (any(records$Status == "missing_score"))
      "Verify blank scores against the original forms. Do not replace them with zero.",
    if (any(records$Reassigned))
      "Confirm the actual rater for each reassigned rating before comparing raters.",
    if (any(!assigned %in% c(roster$Rater, rated$Rater)))
      "Rater comparison totals include substitutes with no scores. Check their missing forms.",
    if (coverage$rotation$SwitchedPairs > 0L || any(records$Reassigned))
      paste("Check how raters were assigned. If selection used prior performance,",
            "identify the scores used and whether the analysis accounts for them.", sep = "\n"),
    if (any(coverage$groups$shared == 1L))
      "Only one partner has conversation ratings. Verify participation and the missing partner's form.",
    if (!coverage$all_members_both_tasks && !any(coverage$groups$Both == 0L))
      "Verify participation for each person missing an individual or shared task.",
    if (coverage$distinct_scores < 2L)
      "There is no score variation. Check the scoring scale and data entry before estimation."
  )
  list(records = records, planned = planned, observed = coverage, rating_min = rating_min, rating_max = rating_max,
       review = as.character(review))
}

# A switch exchanges the two partners' raters between tasks, even if planned.
.mfrm_ga_rotation <- function(d, members, groups, bounds) {
  person <- match(d$Person, members$Person)
  shared <- d$Task == "shared"
  solo <- d$Rater[!shared][match(members$Person, d$Person[!shared])]
  talk <- d$Rater[shared][match(members$Person, d$Person[shared])]
  first <- match(groups$Group, members$Group)
  other <- match(members$Partner[first], members$Person)
  single <- members$individual == 1L & members$shared == 1L
  swapped <- solo[first] != solo[other] & solo[first] == talk[other] & solo[other] == talk[first]
  swapped[!single[first] | !single[other]] <- NA
  # Count people once, including those with multiple raters on a task.
  overlap <- unique(person[members$Both[person] & d$Rater != solo[person]])
  status <- if (is.null(bounds)) "Schedule only" else "Not checked"
  if (!is.null(bounds) && all(single) && length(unique(d$Rater)) == 2L &&
      length(unique(d$Criterion)) == 2L && all(solo[first] != solo[other]) &&
      all(talk[first] != talk[other])) {
    status <- "No swaps"
    if (any(swapped)) {
      # Orient by actual rater, never by row order, ID order or observed range.
      use <- shared & d$Group %in% groups$Group[swapped]
      r <- d$Rater[use]
      y <- d$Score[use]
      a <- r == r[1L]
      separated <- all(y == ifelse(a, bounds[1L], bounds[2L])) ||
        all(y == ifelse(a, bounds[2L], bounds[1L]))
      status <- if (separated) "Detected" else "Pattern absent"
    }
  }
  list(swapped = swapped, counts = data.frame(Pairs = nrow(groups),
    ClassifiablePairs = sum(!is.na(swapped)), SwitchedPairs = sum(swapped, na.rm = TRUE),
    SharedPersons = length(overlap), Separation = status))
}

.mfrm_ga_coverage <- function(d, roster, members, bounds = NULL, assigned = d$Rater) {
  tasks <- c("individual", "shared")
  count <- function(x, ids) tabulate(match(x, ids), nbins = length(ids))
  groups <- data.frame(Group = unique(members$Group))
  for (task in tasks) {
    ids <- d$Person[d$Task == task]
    members[[task]] <- count(ids, members$Person)
    groups[[task]] <- count(members$Group[members$Person %in% ids], groups$Group)
  }
  members$Both <- members$individual > 0 & members$shared > 0
  groups$Both <- count(members$Group[members$Both], groups$Group)
  rotation <- .mfrm_ga_rotation(d, members, groups, bounds)
  groups$Switched <- rotation$swapped
  links <- unique(d[c("Group", "Rater", "Task")])
  tasks <- data.frame(Task = tasks, Ratings = count(d$Task, tasks),
    Persons = count(unique(d[c("Person", "Task")])$Task, tasks),
    Raters = count(unique(d[c("Rater", "Task")])$Task, tasks))
  components <- if (nrow(d)) mfrm_bipartite_components(d, "Rater", "person")$summary$Components else 0L
  locations <- .mfrm_ga_locations(d, roster, assigned)
  blocks <- list(Individual = locations$persons$Individual, Conversation = locations$persons$Conversation,
                 Pair = locations$groups$Block, Rater = locations$raters$Block)
  available <- vapply(blocks, function(x) {
    if (anyNA(x)) NA_real_ else sum(choose(tabulate(x), 2))
  }, 0)
  comparisons <- data.frame(Target = names(blocks), Identifiable = available,
                            Total = choose(lengths(blocks), 2), row.names = NULL)
  review <- if (is.na(locations$rank)) {
    locations$reason
  } else if (any(groups$Both == 0L)) {
    "Some pairs have no member rated on both tasks. Check individual and conversation records for those pairs."
  } else if (any(comparisons$Identifiable < comparisons$Total)) {
    if (available[["Rater"]] < choose(length(blocks$Rater), 2))
      "Check which raters share performances and who rates each partner's individual task."
    else "Check participants missing a task and the distribution of criteria across pairs."
  }
  list(tasks = tasks, members = members, groups = groups, links = links,
       components = components, all_members_both_tasks = all(members$Both),
       locations = locations, comparisons = comparisons, review = as.character(review),
       rotation = rotation$counts)
}
