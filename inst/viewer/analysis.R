engine <- as.character(utils::packageVersion("mfrmr"))

# The live data and the saved script use the same fixed expressions.
examples <- list(
  core = list(
    label = "Compare raters", source = quote(mfrmr::mfrmr_example_core),
    question = "Which rater is stricter, R01 or R04?",
    before = "All four raters scored the same 48 people on four criteria. Keep the settings and select Fit model.",
    tab = "Measures",
    after = "Compare R01 and R04 under Facet locations. In this RSM, a higher rater location predicts lower marks on the same work. To check uncertainty, try Compare two levels."),
  operational = list(
    label = "Incomplete assignments", source = quote(mfrmr::mfrmr_example_operational),
    question = "Can raters be linked without scoring everyone?",
    before = "Two of six raters scored each person. Trace the links in the network, then select Fit model.",
    tab = "Design",
    after = "Trace a path from R01 to R04. Did they score anyone in common? Compare the 282 ratings here with the 288 in the plan."),
  half = list(
    label = "Half-point grades", source = quote(transform(mfrmr::mfrmr_example_core, Score = (Score + 1) / 2)),
    grades = c(1, 1.5, 2, 2.5),
    question = "How does the model use half points?",
    before = "The same four categories as in Compare raters are now labelled 1, 1.5, 2 and 2.5. Check the scale, then select Fit model.",
    tab = "Category curves",
    after = "Trace the four curves for one rating context. Then open Descriptives to find the mean in the original score units."),
  bias = list(
    label = "Local bias", source = quote(mfrmr::mfrmr_example_bias),
    question = "Does R04 score Accuracy unusually strictly?",
    before = "The simulation includes an extra penalty for R04 on Accuracy. Select Fit model to investigate whether it is detectable.",
    tab = "Bias analysis",
    after = "Choose Rater as target and Criterion as context, then select Run bias analysis.")
)

read_ratings <- function(path, roster = FALSE) {
  bytes <- if (is.raw(path)) path else readBin(path, "raw", n = file.size(path))
  if (any(bytes == as.raw(0))) {
    stop("This file contains binary or UTF-16 data. Choose a UTF-8 CSV file.")
  }
  stream <- rawConnection(bytes)
  on.exit(close(stream))
  lines <- readLines(stream, encoding = "UTF-8", warn = FALSE)
  if (length(lines) < 2L || !all(validUTF8(lines))) {
    stop("Choose a UTF-8 CSV file with a header and at least one rating row.")
  }
  lines[1L] <- sub("^\ufeff", "", lines[1L])
  con <- textConnection(lines)
  on.exit(close(con), add = TRUE)
  widths <- utils::count.fields(con, sep = ",", quote = "\"", comment.char = "")
  # read.csv can silently turn a malformed ID such as a"b" into ab.
  field <- '([^",]*|"([^"]|"")*")'
  if (anyNA(widths) || length(unique(widths)) != 1L ||
      !all(grepl(paste0("^", field, "(,", field, ")*$"), lines))) {
    stop("Check the number of fields in each row, misplaced quotes and line breaks within cells.")
  }
  x <- utils::read.csv(text = lines, colClasses = "character", na.strings = NULL,
                       check.names = FALSE, row.names = NULL, fill = FALSE)
  if (!nrow(x) || ncol(x) < (if (roster) 2L else 3L) || any(!nzchar(trimws(names(x)))) || anyDuplicated(names(x))) {
    if (roster) stop("Supply a plan with unique column names for the unit and each facet.")
    stop("Supply person, score and facet columns. Check for blank or duplicate column names.")
  }
  x
}

facet_candidates <- function(data) {
  detail <- vapply(data, function(column) {
    x <- as.character(column)
    if (anyNA(x) || any(!nzchar(trimws(x)) | x == "NA" | trimws(x) != x)) return("check IDs")
    n <- length(unique(x))
    if (n < 2L) "constant" else if (n == length(x)) "all unique" else paste(n, "levels")
  }, "", USE.NAMES = FALSE)
  ids <- names(data)
  choices <- stats::setNames(ids, paste0(ids, " (", detail, ")"))
  choices[order(detail %in% c("constant", "all unique", "check IDs"))]
}

parse_grades <- function(text) {
  if (!length(text) || !nzchar(trimws(text)) || grepl(",\\s*$", text))
    stop("List every permitted score in increasing order, for example 0, 0.5, 1, 1.5, 2.")
  values <- trimws(strsplit(text, ",", fixed = TRUE)[[1L]])
  if (length(values) < 2L || length(values) > 100L ||
      any(!grepl("^[+-]?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][+-]?[0-9]+)?$", values)))
    stop("Enter 2 to 100 numeric grades separated by commas. Use a decimal point.")
  .mfrm_rating_scale(as.numeric(values))
}

prepare_ratings <- function(data, person, score, facets, lo, hi, missing = "", work = NULL, grades = NULL) {
  columns <- c(person, score, facets)
  if (length(person) != 1L || length(score) != 1L || !length(facets) ||
      anyDuplicated(columns) || !all(columns %in% names(data))) {
    stop("Choose distinct columns for Unit ID, Score and at least one facet.")
  }
  if (is.null(grades) && (length(lo) != 1L || length(hi) != 1L || !is.numeric(lo) || !is.numeric(hi) ||
      any(!is.finite(c(lo, hi))) || lo >= hi || any(c(lo, hi) != trunc(c(lo, hi))) ||
      any(abs(c(lo, hi)) > .Machine$integer.max) || hi - lo >= 100)) {
    stop("Enter the minimum and maximum for 2 to 100 consecutive integers, or choose List all scores for decimal grades.")
  }
  if (length(work) && (length(work) != 1L || !work %in% names(data) || work == score)) {
    stop("Choose a response ID column separate from the score.")
  }
  for (id in unique(c(person, facets, work))) {
    v <- data[[id]]
    if (anyNA(v) || any(!nzchar(trimws(v)) | v != trimws(v) | v == "NA")) {
      stop("Check column '", id, "' for blank IDs, NA or leading or trailing spaces.")
    }
  }
  raw <- trimws(as.character(data[[score]]))
  missing <- trimws(missing)
  code <- suppressWarnings(as.numeric(missing))
  value <- suppressWarnings(as.numeric(raw))
  omit <- is.na(raw) | raw %in% c("", "NA", missing)
  if (is.finite(code)) {
    if (is.null(grades)) {
      overlap <- code >= lo && code <= hi && code == trunc(code)
      omit <- omit | (is.finite(value) & value == code)
    } else {
      overlap <- !is.na(.mfrm_grade_index(code, grades))
      omit <- omit | (is.finite(value) & abs(value - code) <= .mfrm_grade_tol(value, code))
    }
    if (overlap) stop("The missing code overlaps a valid score.")
  }
  if (is.null(grades)) {
    bad <- !omit & (!is.finite(value) | !grepl("^[+-]?[0-9]+([.]0+)?$", raw) |
                      value < lo | value > hi)
    if (any(bad)) stop("The score in data row ", which(bad)[1L],
      " is out of range or is not an integer. For decimal grades, choose List all scores.")
    kept_scores <- as.integer(value[!omit])
  } else {
    index <- .mfrm_grade_index(value, grades)
    bad <- !omit & (is.na(index) | !grepl("^[+-]?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][+-]?[0-9]+)?$", raw))
    if (any(bad)) stop("The score in data row ", which(bad)[1L],
      " is outside the declared grades. Check the rubric and missing code.")
    kept_scores <- grades[index[!omit]]
  }
  if (all(omit)) stop("No ratings remain after removing missing scores.")
  kept <- data[!omit, union(columns, work), drop = FALSE]
  kept[[score]] <- kept_scores
  kept
}

model_notes <- c(
  RSM = "All levels share the same step thresholds. Each facet level has its own location, such as rater severity or task difficulty.",
  PCM = "Each level of the selected facet has its own step thresholds. Discrimination is common across levels.",
  GPCM = "Choose the facet whose levels have separate thresholds and the facet whose levels have separate discriminations. Discrimination alone does not measure rater quality."
)
method_notes <- c(
  MML = "Calibration averages over a normal distribution of person abilities. Estimates depend on this population assumption.",
  JML = "Person abilities and facet locations are estimated jointly. Estimates can be biased when each person has few ratings.",
  CML = "Calibration conditions on each person's sum of category indices. It does not estimate the population variance of ability."
)

design_args <- function(params, judge = NULL, work = NULL) {
  params$method <- params$slope_facet <- NULL
  params$design_rank <- TRUE
  params$keep_graph <- TRUE
  params$rater_facet <- judge
  params$response_id <- work
  params
}

plan <- function(data, sample, person, score, facets, lo, hi, missing, model, method, step, slope,
                 judge = NULL, work = NULL, grade_list = NULL, example = if (sample) "core") {
  if (identical(judge, "")) judge <- NULL
  if (identical(work, "")) work <- NULL
  if (length(judge) != length(work) || (length(judge) &&
      (length(judge) != 1L || !judge %in% facets || judge == work))) {
    stop("To check overlap, choose a rater facet and a separate response ID column.")
  }
  declared <- if (!is.null(grade_list)) parse_grades(grade_list)
  ratings <- prepare_ratings(data, person, score, facets, lo, hi, missing, work, declared)
  if (length(model) != 1L || length(method) != 1L ||
      !model %in% names(model_notes) || !method %in% names(method_notes)) {
    stop("Choose a model and an estimation method.")
  }
  if (model == "GPCM" && method != "MML") stop("Choose MML for GMFRM in the viewer.")
  if (model != "RSM" && (length(step) != 1L || !step %in% facets ||
                        step %in% c("Common", "RSM"))) {
    stop("Choose a facet for the step thresholds. The names Common and RSM are reserved.")
  }
  if (model == "GPCM" && (length(slope) != 1L || !slope %in% facets)) {
    stop("Choose a facet for discrimination.")
  }
  params <- list(person = person, facets = facets, score = score, model = model,
                 method = method)
  if (is.null(declared)) {
    params$rating_min <- lo
    params$rating_max <- hi
    grades <- seq.int(lo, hi)
  } else {
    params$rating_levels <- grades <- declared
  }
  if (model != "RSM") params$step_facet <- step
  if (model == "GPCM") params$slope_facet <- slope
  overlap <- if (length(work)) design_args(params, judge, work)
  list(sample = sample, example = example, params = params, ratings = ratings, missing = missing, overlap = overlap,
       rows = nrow(data), persons = length(unique(data[[person]])),
       retained = length(unique(ratings[[person]])),
       duplicate = sum(duplicated(ratings[c(person, facets)])),
       grades = grades, unused = setdiff(grades, ratings[[score]]))
}

# The plan can be restricted to the audit. The chosen rater still applies to the fit.
fit_args <- function(p, assignment_plan) {
  args <- p$params
  if (length(p$overlap)) args$rating_records$rater <- p$overlap$rater_facet
  if (isTRUE(p$use_plan)) args$rating_records$plan <- assignment_plan
  args
}

replay <- function(p) {
  show_source <- function(name, fn) paste0(name, " <- ", paste(deparse(fn), collapse = "\n"))
  show_call <- function(expr) paste(deparse(expr, control = c("keepInteger", "niceNames", "digits17")), collapse = "\n")
  a <- p$params
  prep <- call("prepare_ratings", quote(raw), a$person, a$score, a$facets,
               a$rating_min, a$rating_max, p$missing, p$overlap$response_id, a$rating_levels)
  args <- if (length(p$overlap)) p$overlap else design_args(a)
  audit <- as.call(c(list(quote(mfrmr::check_mfrm_connectivity), quote(ratings)), args))
  fit <- as.call(c(list(quote(mfrmr::fit_mfrm), quote(ratings)), fit_args(p, quote(roster[assignment_keys]))))
  paste(c(
    paste("# Analysis created with mfrmr", engine),
    paste("#", R.version.string),
    paste0("if (as.character(utils::packageVersion('mfrmr')) != '", engine,
           "') warning('Different mfrmr version. Verify results against the saved report.')"),
    "# Reset generated outputs when rerunning another analysis in this session.",
    "raw <- roster <- ratings <- data_audit <- links <- identification <- descriptives <- NULL",
    "fit <- review <- comparison <- bias <- overlap <- NULL",
    "comparisons <- list()",
    "network <- measurement_plot <- wright_plot <- category_curves_plot <- NULL",
    "pathway_plot <- residual_qq_plot <- bias_plot <- NULL",
    "# Input data and optional assignment plan",
    show_source("read_ratings", read_ratings),
    show_source("restore_input", restore_input),
    input_code("raw", p$input),
    if (is.null(p$roster_input)) "roster <- NULL" else input_code("roster", p$roster_input),
    if (p$sample) "raw$Score <- as.numeric(raw$Score)",
    paste0("assignment_keys <- ", show_call(c(a$person, a$facets))),
    "# Prepare ratings and reconcile each row",
    if (length(a$rating_levels)) c(show_source(".mfrm_grade_tol", .mfrm_grade_tol),
                                   show_source(".mfrm_grade_index", .mfrm_grade_index)),
    show_source("prepare_ratings", prepare_ratings),
    paste0("ratings <- ", show_call(prep)),
    show_source("viewer_audit", viewer_audit),
    paste0("data_audit <- ", show_call(call("viewer_audit", quote(raw), quote(ratings),
      a$person, a$facets, a$score, p$overlap$response_id, quote(roster)))),
    "print(data_audit$summary)",
    "# Check assignment and category use",
    paste0("links <- ", show_call(audit)),
    "print(links)",
    show_source("viewer_identification", viewer_identification),
    paste0("identification <- ", show_call(call("viewer_identification", quote(ratings),
        a$person, a$facets, quote(links$design_rank)))),
    "print(identification)",
    show_source("rating_counts", rating_counts),
    show_call(call("print", call("rating_counts", quote(ratings), a$facets, a$score, p$grades))),
    show_source("viewer_descriptives", viewer_descriptives),
    paste0("descriptives <- ", show_call(call("viewer_descriptives", quote(ratings),
                                             a$person, a$facets, a$score, p$grades))),
    "print(descriptives)",
    if (length(p$overlap)) c(
      'overlap <- summary(links, unit = "response")',
      'print(overlap$pair_counts)', 'print(overlap$components)', 'print(overlap$shared)',
      show_source("workload", workload),
      deparse(call("print", call("workload", quote(ratings), p$overlap$rater_facet, a$person)))),
    "# Fit the selected model",
    paste0("fit <- ", show_call(fit)),
    show_source("explain_readiness", .mfrm_viewer_readiness),
    "review <- explain_readiness(summary(fit))", "print(review)",
    "print(mfrmr::glance(fit))", "print(summary(fit))",
    "print(summary(fit)$person_intervals$checks)",
    'print(mfrmr::tidy(fit, component = "persons"))',
    "print(mfrmr::tidy(fit))", 'print(mfrmr::tidy(fit, component = "steps"))',
    if (a$model == "GPCM") 'print(mfrmr::tidy(fit, component = "slopes"))'
  ), collapse = "\n")
}

inspect_design <- function(p) {
  args <- if (length(p$overlap)) p$overlap else design_args(p$params)
  warnings <- character()
  links <- withCallingHandlers(
    do.call(mfrmr::check_mfrm_connectivity, c(list(data = p$ratings), args)),
    warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
  rank <- links$design_rank
  if (!isTRUE(rank$full_rank) || isTRUE(links$informative_connectivity$extreme_only_bridge)) {
    warnings <- c(warnings, links$diagnosis)
  }
  overlap <- if (length(p$overlap)) {
    by_work <- summary(links, unit = "response")
    list(persons = links$rater_linkage$n_components, groups = nrow(by_work$components),
         direct = by_work$pair_counts$Direct, possible = by_work$pair_counts$Possible,
         membership = by_work$components, pairs = by_work$shared,
         counts = workload(p$ratings, p$overlap$rater_facet, p$params$person))
  }
  a <- p$params
  list(links = links,
       identification = viewer_identification(p$ratings, a$person, a$facets, rank),
       counts = rating_counts(p$ratings, a$facets, a$score, p$grades),
       groups = links$n_subsets, rank = rank$rank, columns = rank$columns,
       deficit = rank$deficit, overlap = overlap, warnings = unique(warnings))
}

estimate <- function(p, design = inspect_design(p)) {
  warnings <- design$warnings
  result <- withCallingHandlers({
    args <- c(list(data = p$ratings), fit_args(p, p$roster[c(p$params$person, p$params$facets)]))
    fit <- do.call(mfrmr::fit_mfrm, args)
    s <- summary(fit)
    list(fit = fit, info = mfrmr::glance(fit), review = s$inference_guide, reasons = s$readiness$reason_codes,
         design = design, overlap = design$overlap, checks = s$person_intervals$checks,
         scope = s$inference_scope, methods = s$methods_specification, panel = s$panel_size,
         category_use = s$category_use, location_note = s$location_note,
         units = mfrmr::tidy(fit, component = "persons"),
         facets = mfrmr::tidy(fit), steps = mfrmr::tidy(fit, component = "steps"),
         slopes = if (p$params$model == "GPCM") mfrmr::tidy(fit, component = "slopes"))
  }, warning = function(w) {
    warnings <<- c(warnings, conditionMessage(w))
    invokeRestart("muffleWarning")
  })
  result$warnings <- unique(warnings)
  if (!is.null(p$input)) result$code <- replay(p)
  result
}

workload <- function(ratings, judge, unit) {
  ids <- ratings[[judge]]
  raters <- sort(unique(ids))
  data.frame(Rater = raters, Ratings = tabulate(match(ids, raters)),
             Units = tabulate(match(ids[!duplicated(ratings[unique(c(judge, unit))])], raters)))
}

compare_levels <- function(fit, p, facet, first, second) {
  expr <- substitute(mfrmr::mfrm_contrasts(fit,
    contrasts = list(Difference = stats::setNames(c(1, -1), LABELS)), facet = FACET, response_id = WORK),
    list(LABELS = c(first, second), FACET = facet, WORK = p$overlap$response_id))
  warnings <- character()
  z <- withCallingHandlers(summary(eval(expr)), warning = function(w) {
    warnings <<- c(warnings, conditionMessage(w))
    invokeRestart("muffleWarning")
  })
  judge <- p$overlap$rater_facet
  list(label = paste(facet, first, "minus", second), first = first, second = second,
       rater = if (length(judge)) identical(facet, judge) else tolower(facet) == "rater",
       varying = length(p$grades) > 2L && identical(p$params$step_facet, facet), table = z, warnings = unique(warnings),
       code = paste(c(paste0("comparison <- ", paste(deparse(expr), collapse = "\n")),
                      "print(summary(comparison))"), collapse = "\n"))
}

rating_counts <- function(ratings, facets, score, levels) {
  grades <- factor(ratings[[score]], levels = levels)
  do.call(rbind, lapply(facets, function(f) {
    counts <- table(ratings[[f]], grades)
    data.frame(Facet = f, Level = rownames(counts), Ratings = as.integer(rowSums(counts)),
               counts = unclass(counts), row.names = NULL, check.names = FALSE) |>
      stats::setNames(c("Facet", "Level", "Ratings", paste("Score", colnames(counts))))
  }))
}

network_choices <- function(d) {
  g <- d$links$graph
  pairs <- utils::combn(c(g$person, g$facets), 2, simplify = FALSE)
  out <- lapply(pairs, function(pair)
    list(label = paste(pair, collapse = " \u00d7 "), args = list(type = "facets", facets = pair),
         explanation = "Edges join observed levels of these two columns. Other facets are collapsed."))
  if (!is.null(g$rater)) {
    rater <- function(unit, id, type) {
      label <- sprintf("%s linked by %s (%s)", g$rater, id, if (unit == "person") "unit" else "response")
      if (type == "overlap") label <- paste("Overlap matrix", label, sep = " / ")
      list(label = label, args = list(type = type, unit = unit),
           explanation = if (type == "overlap")
             "Both axes list raters by connected group. A blank cell means no direct overlap. Grey marks the diagonal."
           else paste("Each node is a rater. Edges count shared",
                      if (unit == "response") "performances within units." else "units, which may involve different performances."))
    }
    by_unit <- function(type) c(
      if (!is.null(g$response_id)) list(rater("response", g$response_id, type)),
      list(rater("person", g$person, type)))
    # Use a matrix where the circular plot would suppress labels.
    many <- length(unique(g$data[[g$rater]])) > 24L
    out <- if (many) c(by_unit("overlap"), by_unit("raters"), out)
           else c(by_unit("raters"), out, by_unit("overlap"))
  }
  out
}

network_plot <- function(links, choice) {
  matrix_view <- choice$args$type == "overlap"
  args <- c(choice$args, list(palette = "viridis", base_size = if (matrix_view) 10 else 12))
  call <- as.call(c(list(quote(graphics::plot), quote(links)), args))
  expr <- substitute(PLOT + ggplot2::labs(title = NULL, subtitle = NULL), list(PLOT = call))
  if (matrix_view) {
    resp <- choice$args$unit == "response"
    groups <- if (resp) nrow(summary(links, unit = "response")$components) else links$rater_linkage$n_components
    label <- if (resp) "Shared responses" else "Shared units"
    caption <- sprintf("%s per rater pair. Connected groups: %d.\nBlank: none shared. Grey: same rater.", label, groups)
    expr <- substitute(PLOT + ggplot2::labs(caption = TEXT) +
      ggplot2::guides(fill = ggplot2::guide_colourbar(title = LABEL)),
      list(PLOT = expr, TEXT = caption, LABEL = label))
  } else if (identical(choice$args$unit, "person")) {
    expr <- substitute(PLOT + ggplot2::guides(linewidth = ggplot2::guide_legend(title = "Shared units")),
                       list(PLOT = expr))
  }
  list(plot = eval(expr), note = paste(choice$label, "\u00b7", choice$explanation),
       code = paste0("network <- ", paste(deparse(expr), collapse = "\n"), "\nif (interactive()) print(network)"))
}

curve_contexts <- function(p) {
  x <- unique(p$ratings[p$params$facets])
  x[] <- lapply(x, as.character)
  rownames(x) <- NULL
  x
}
