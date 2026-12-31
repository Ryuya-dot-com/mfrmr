check_bias_size <- function(enc, facets) {
  # The native solver allocates the full grid, then compares contexts within
  # each target. Count distinct observed cells before any person exclusions.
  i <- match(facets, enc$facets)
  levels <- enc$facet_n_levels[i]
  target <- enc$facet_mat0[, i[1L]]
  key <- as.double(target) * levels[2L] + enc$facet_mat0[, i[2L]]
  counts <- tabulate(target[!duplicated(key)] + 1L)
  pairs <- sum(choose(counts, 2L))
  # Allow for a vector per grid slot and temporary copies of each result row.
  bytes <- 24 * prod(levels) + 1024 * (sum(counts) + pairs)
  if (bytes > 256 * 1024^2) {
    stop(sprintf(paste("This selection has %.0f possible cells and up to %.0f contrasts.",
                       "The estimated workspace exceeds the viewer's 256 MiB limit.",
                       "Check the facet roles or run mfrmr::estimate_bias() in R with sufficient memory."),
                 prod(levels), pairs), call. = FALSE)
  }
}

viewer_bias <- function(fit, first, second) {
  facets <- unname(c(first, second))
  if (length(first) != 1L || length(second) != 1L || !is.character(facets) ||
      anyDuplicated(facets) || !all(facets %in% fit$encoding$base_facets)) {
    stop("Choose two different fitted facets for the target and context.", call. = FALSE)
  }
  check_bias_size(fit$encoding, facets)
  expr <- substitute(mfrmr::estimate_bias(fit, interaction_facets = PAIR, method = "local",
    df_method = "facets", endpoint_adjustment = "facets", p_adjust = "holm"), list(PAIR = facets))
  # Keep unavailable estimates visible on white, without repeating the
  # plot's messages about corrections and withheld rows in the report.
  forest <- quote(suppressMessages(
    graphics::plot(bias, type = "forest", palette = "viridis", top_n = 20L) +
      ggplot2::scale_colour_viridis_d(end = .55, drop = FALSE) +
      ggplot2::labs(x = "Local shift (logits) with individual 95% t intervals where available") +
      ggplot2::theme_classic(base_size = 11) + ggplot2::theme(legend.position = "bottom")))
  warnings <- character()
  withCallingHandlers({
    bias <- eval(expr)
    cells <- bias$table
    pairs <- bias$pairwise
    if (!nrow(cells)) stop("No active ratings with usable unit measures for this pair.", call. = FALSE)
    estimable <- sum(is.finite(cells$BiasSize))
    plot <- if (estimable) eval(forest)
  }, warning = function(w) {
    warnings <<- c(warnings, conditionMessage(w))
    invokeRestart("muffleWarning")
  })

  inference <- c(Lower95 = "95% lower", Upper95 = "95% upper", t = "t", df = "df",
                 pValue = "p", pAdj = "Holm p", InferenceStatus = "Inference", InferenceReason = "Reason")
  display <- function(x, labels) {
    if (!nrow(x)) return(data.frame())
    out <- x[names(labels)]
    names(out) <- unname(labels)
    # A single rating can yield a local shift and curvature but no t test.
    out$t[!is.finite(out$p)] <- NA_real_
    out
  }
  corrected <- any(cells$Endpoint != "none")
  indexed <- "ObservedIndexSum" %in% names(cells)
  cell_table <- display(cells, c(
    LevelA = "Target", LevelB = "Context", ActiveRows = "Active rows",
    BiasSize = "Shift (logits)", BiasSE = "SE", inference,
    ObsExpAvg = "Mean observed minus expected", CellStatus = "Cell status",
    if (indexed) c(ObservedIndexSum = "Observed index total", ExpectedIndexSum = "Expected index total",
                   if (corrected) c(AdjustedIndexSum = "Adjusted index total")),
    if (corrected) c(Endpoint = "Endpoint", ObsScore = "Observed total", ExpScore = "Expected total",
                     AdjustedScore = "Adjusted total", CrossedExpected = "Crossed expected")))
  comparisons <- display(pairs, c(
    TargetLevel = "Target", Context1 = "Context 1", Context2 = "Context 2",
    ActiveRows1 = "Rows 1", ActiveRows2 = "Rows 2", Contrast = "Difference (logits)",
    ContrastSE = "SE", inference, if (corrected) c(CrossedExpected = "Crossed expected")))

  n_cell <- sum(is.finite(cells$pValue))
  n_pair <- sum(is.finite(pairs$pValue))
  if (n_cell < nrow(cells) || n_pair < nrow(pairs)) {
    warnings <- c(warnings, paste(if (n_cell + n_pair) "Some tests are withheld." else "All tests are withheld.",
                                  "Check each reason. A missing test leaves the difference unresolved."))
  }
  if (any(cells$CrossedExpected %in% TRUE)) {
    warnings <- c(warnings, "An endpoint adjustment crossed the expected total. Check the affected shifts and contrasts against the original ratings.")
  }
  note <- paste(c(
    sprintf("For %s (target) within %s (context), a positive shift means %s than the calibration predicts.", first, second,
            tolower(cells$PositiveDirection[1L])),
    "Observed minus expected is in rubric points. Only cells with active ratings are included.",
    if (indexed) paste("Shifts use category indices starting at zero. With unequal spacing,",
                       "the index and grade differences can point in opposite directions."),
    if (indexed && corrected) "An adjusted grade total is unavailable when unequal grade spacing prevents conversion.",
    if (corrected) "At an endpoint the category total moves inward by half the smallest active weight.",
    if (nrow(pairs)) "Each contrast is context 1 minus context 2 for the same target. Contrast tests use RajuSA-Welch degrees of freedom."
    else "No target has two active contexts to compare.",
    sprintf("Tests available for %d of %d cells and %d of %d contrasts.", n_cell, nrow(cells), n_pair, nrow(pairs)),
    "Holm adjusts p-values separately in each table. Individual 95% t intervals are unadjusted.",
    "These checks hold the calibration and unit estimates fixed. Review assignments and repeated ratings before interpreting a shift.",
    if (estimable < nrow(cells)) sprintf("Shifts unavailable for %d cells.", nrow(cells) - estimable),
    if (estimable > 20L) sprintf("The plot shows 20 of %d finite shifts, ordered by absolute shift divided by SE where available.", estimable)
  ), collapse = " ")
  code <- paste(c(
    paste0("bias <- ", paste(deparse(expr), collapse = "\n")),
    "print(bias$summary)", "print(utils::head(bias$table, 20L))",
    "print(utils::head(bias$pairwise, 20L))",
    if (estimable) c(paste0("bias_plot <- ", paste(deparse(forest), collapse = "\n")),
                     "if (interactive()) print(bias_plot)")
  ), collapse = "\n")
  list(table = cell_table, pairwise = comparisons, direction = tolower(cells$PositiveDirection[1L]),
       note = note, warnings = unique(warnings),
       code = code, plot = plot)
}
