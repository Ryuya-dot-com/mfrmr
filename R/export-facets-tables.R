#' Export FACETS-style element, local bias and pairwise tables
#'
#' Write one Excel worksheet for each of Tables 7, 13 and 14 from a fitted
#' mfrmr calibration. [mfrmr_output_guide()] explains the headings and links
#' to the FACETS manual.
#'
#' @param fit A calibration from [fit_mfrm()].
#' @param file Output workbook path. The default creates a temporary file.
#'   An existing file at the chosen path is replaced on successful export.
#' @param format Workbook format, currently `"xlsx"` (requires **openxlsx**).
#' @param interaction_facets Target and context for the local bias analysis,
#'   as in [estimate_bias()]. By default each distinct non-person facet pair
#'   is screened with the earlier facet in the fitted order as target.
#' @param p_adjust Multiplicity adjustment from [stats::p.adjust()]. The
#'   default is Holm, applied separately to cells and to pairwise contrasts
#'   within each facet pair.
#' @return The workbook path, invisibly.
#' @details Table 7 includes persons and non-person facet elements in logits
#'   and Fair averages on the rubric scale. The sheet records the estimator
#'   and person scoring method. Tables 13 and 14 use the local fixed-calibration
#'   screen and the FACETS RajuSA-Welch df convention for pairwise contrasts.
#'   The contrast uses the first context minus the second. Unadjusted and
#'   adjusted probabilities have separate headings. A single non-person
#'   facet produces empty bias sheets with headers. A blank numeric cell
#'   means unavailable. Infinite estimates appear as signed text.
#' @examples
#' if (requireNamespace("openxlsx", quietly = TRUE)) {
#'   fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
#'   path <- export_facets_tables(fit, interaction_facets = c("Rater", "Criterion"))
#'   openxlsx::getSheetNames(path)
#' }
#' @export
export_facets_tables <- function(fit, file = tempfile(fileext = ".xlsx"), format = "xlsx",
                                 interaction_facets = NULL, p_adjust = "holm") {
  .mfrm_validate_fit(fit)
  if (!identical(format, "xlsx")) stop("Choose format = 'xlsx'.", call. = FALSE)
  if (!requireNamespace("openxlsx", quietly = TRUE))
    stop("Install openxlsx to write Excel workbooks.", call. = FALSE)
  if (!is.character(file) || length(file) != 1L || is.na(file) || !nzchar(file) ||
      !dir.exists(dirname(file)) || dir.exists(file))
    stop("Supply a workbook file path in an existing directory.", call. = FALSE)
  p_adjust <- match.arg(p_adjust, stats::p.adjust.methods)
  facets <- fit$encoding$base_facets
  if (!is.null(interaction_facets) && !identical(interaction_facets, "all") &&
      (length(interaction_facets) != 2L || anyDuplicated(interaction_facets) ||
       !all(interaction_facets %in% facets)))
    stop("Choose distinct fitted target and context facets.", call. = FALSE)

  guide <- mfrmr_output_guide("all")
  labels <- function(table) {
    g <- guide[guide$Table == table & !is.na(guide$Column), ]
    headings <- stats::setNames(g$Term, g$Column)
    if ("pValue" %in% names(headings)) {
      headings["pValue"] <- "Prob. (unadjusted)"
      headings["pAdj"] <- paste0("pAdj (", p_adjust, ")")
    }
    headings
  }
  element <- c(ObsCount = "Rating count (weighted)", ObsAvg = "Observed average", labels(7))
  persons <- data.frame(Facet = fit$encoding$person_col, Level = fit$person$Person,
                        Sign = 1, fit$person[names(element)], check.names = FALSE)
  elements <- rbind(persons, fit$facets[names(persons)])
  bias <- if (length(facets) >= 2L)
    estimate_bias(fit, interaction_facets = interaction_facets, method = "local",
                  df_method = "facets", p_adjust = p_adjust)

  status <- c(InferenceStatus = "Inference status", InferenceReason = "Reason")
  cell <- c(FacetA = "Target facet", LevelA = "Target element", FacetB = "Context facet",
            LevelB = "Context", labels(13), CellStatus = "Cell status", status)
  pair_terms <- labels(14)
  pair_terms <- pair_terms[names(pair_terms) != "Measure1"]
  pair <- c(TargetFacet = "Target facet", TargetLevel = "Target element", ContextFacet = "Context facet",
            Context1 = "Context 1", Context2 = "Context 2", Measure1 = "Target measure 1",
            Measure2 = "Target measure 2", SE1 = "Target SE 1", SE2 = "Target SE 2",
            pair_terms, TestType = "Test", status)

  select <- function(x, headings) {
    if (!NROW(x)) {
      x <- as.data.frame(matrix(nrow = 0L, ncol = length(headings)))
    } else {
      x <- x[names(headings)]
    }
    stats::setNames(x, unname(headings))
  }
  sheets <- list(
    "Table 7 - Measures" = select(elements, c(Facet = "Facet", Level = "Element", Sign = "Sign", element)),
    "Table 13 - Local bias" = select(bias$table, cell),
    "Table 14 - Pairwise bias" = select(bias$pairwise, pair))
  notes <- c(sprintf("%s / %s calibration. Person scoring: %s. Measures and SEs in logits.",
                     fit$model, fit$method, fit$score_method),
             "One target in one context. Bias size is a logit shift. Obs-Exp Average is in rubric points.",
             "Same target across two contexts. Contrast = measure 1 minus measure 2, in logits.")
  wb <- openxlsx::createWorkbook()
  header <- openxlsx::createStyle(fgFill = "#254963", fontColour = "#FFFFFF", textDecoration = "bold")
  measure_style <- openxlsx::createStyle(numFmt = "0.000")
  probability_style <- openxlsx::createStyle(numFmt = "[<0.0001]0.00E+00;0.0000")
  for (i in seq_along(sheets)) {
    sheet <- names(sheets)[i]
    tab <- sheets[[i]]
    if (nrow(tab) > 1048573L) stop("Too many rows for Excel in ", sheet, ".", call. = FALSE)
    openxlsx::addWorksheet(wb, sheet, gridLines = FALSE)
    note <- if (nrow(tab)) notes[i] else paste(notes[i], "No eligible comparisons.")
    openxlsx::writeData(wb, sheet, note)
    openxlsx::mergeCells(wb, sheet, cols = seq_len(ncol(tab)), rows = 1)
    numeric_columns <- which(vapply(tab, is.numeric, logical(1)))
    values <- tab
    for (j in numeric_columns) values[[j]][!is.finite(values[[j]])] <- NA_real_
    if ("Reason" %in% names(values)) values$Reason[values$Reason %in% ""] <- NA_character_
    openxlsx::writeData(wb, sheet, values, startRow = 3, headerStyle = header,
                        keepNA = FALSE, withFilter = nrow(tab) > 0L)
    if (nrow(tab)) {
      rows <- seq_len(nrow(tab)) + 3L
      prob <- which(names(tab) %in% c("Prob. (unadjusted)", paste0("pAdj (", p_adjust, ")")))
      other <- which(names(tab) %in% c("Sign", "Rating count (weighted)", "Observd Count", "d.f."))
      openxlsx::addStyle(wb, sheet, measure_style, rows, setdiff(numeric_columns, c(prob, other)),
                         gridExpand = TRUE)
      if (length(prob)) openxlsx::addStyle(wb, sheet, probability_style, rows, prob, gridExpand = TRUE)
    }
    # Excel has no numeric infinity. Preserve its sign without converting finite cells to text.
    for (j in numeric_columns) {
      for (row in which(is.infinite(tab[[j]]))) {
        value <- if (tab[[j]][row] > 0) "+Inf" else "-Inf"
        openxlsx::writeData(wb, sheet, value, startRow = row + 3L, startCol = j)
      }
    }
    openxlsx::setColWidths(wb, sheet, seq_len(ncol(tab)), "auto", ignoreMergedCells = TRUE)
    openxlsx::freezePane(wb, sheet, firstActiveRow = 4L, firstActiveCol = 3L)
  }
  # openxlsx 4.2 registers drawing parts even for text-only sheets. Strict readers
  # follow those links and reject the workbook when they find no drawing files.
  wb$worksheets_rels <- lapply(wb$worksheets_rels, function(rels)
    rels[!grepl('Target="../drawings/', rels, fixed = TRUE)])
  staged <- tempfile(tmpdir = dirname(file), fileext = ".xlsx")
  on.exit(unlink(staged), add = TRUE)
  if (!isTRUE(openxlsx::saveWorkbook(wb, staged, returnValue = TRUE)) || !file.rename(staged, file))
    stop("Could not write workbook to ", file, ".", call. = FALSE)
  invisible(file)
}
