.mfrm_table7_elements <- function(fit, cols) {
  fit <- .mfrm_refresh_steps(fit)
  enc <- fit$encoding
  lay <- fit$xi_layout
  exact <- .mfrm_ordinary_jml(fit)
  audit <- if (exact) .mfrm_current_boundary(fit) else fit$boundary_audit
  ready <- .mfrm_readiness(fit)
  scale <- .mfrm_scoring_scale_status(fit)
  p <- data.frame(Facet = enc$person_col, Level = fit$person$Person,
                  Sign = 1, fit$person[cols], check.names = FALSE)
  f <- data.frame(Facet = fit$facets$Facet, Level = fit$facets$Level,
                  Sign = fit$facets$Sign, fit$facets[cols], check.names = FALSE)
  p$InferenceStatus <- rep(ready$status, nrow(p))
  p$InferenceReason <- rep(paste(ready$reason_codes, collapse = "; "), nrow(p))
  f$InferenceStatus <- rep(ready$status, nrow(f))
  f$InferenceReason <- rep(paste(ready$reason_codes, collapse = "; "), nrow(f))

  # Preserve supplied locations even when structural estimates are withheld.
  elements <- function(p, f) {
    fixed <- which(is.finite(enc$person_anchor))
    if (length(fixed)) {
      p$Estimate[fixed] <- enc$person_anchor[fixed]
      p$ModelSE[fixed] <- p$RealSE[fixed] <- NA_real_
      p$InferenceReason[fixed] <- paste(c("fixed_by_design", ready$reason_codes), collapse = "; ")
    }
    rbind(p, f)
  }

  fixed_f <- rep(FALSE, nrow(f))
  for (i in seq_along(enc$base_facets)) {
    rows <- which(f$Facet == enc$base_facets[i])
    ix <- match(f$Level[rows], enc$facet_levels[[i]])
    fixed_f[rows] <- rowSums(abs(.mfrm_facet_basis(enc, i)))[ix] == 0
  }

  if (ready$ready) {
    if ("MLEEstimate" %in% names(fit$facets)) {
      f$ModelSE <- f$RealSE <- NA_real_
      f$InferenceStatus[] <- "review_required"
      f$InferenceReason[] <- "legacy_postprocessed_estimates"
    }
    ext <- .mfrm_extreme_person(fit)
    nonfin_p <- !is.finite(p$Estimate)
    p$ModelSE[nonfin_p] <- p$RealSE[nonfin_p] <- NA_real_
    if (any(ext)) {
      p$InferenceStatus[ext] <- "review_required"
      p$InferenceReason[ext] <- "extreme_person_score"
    }
    other_nf <- nonfin_p & !ext
    if (any(other_nf)) {
      p$InferenceStatus[other_nf] <- "review_required"
      p$InferenceReason[other_nf] <- "nonfinite_person_measure"
    }
    return(elements(p, f))
  }

  if (isTRUE(scale$local)) {
    extra_reasons <- setdiff(ready$reason_codes, c("structural_nonidentification",
      "conditional_location_rank_deficient", "disconnected_design",
      "structural_information_unavailable"))
    if ("MLEEstimate" %in% names(fit$facets))
      extra_reasons <- c("legacy_postprocessed_estimates", extra_reasons)
    se_ok <- !length(extra_reasons)
    local_vcov <- if (se_ok) .mfrm_jml_identified_vcov(fit, audit)
    all_facets_id <- all(vapply(scale$flat_facets, function(m) all(abs(m) <= 1e-8), logical(1)))
    for (i in seq_along(enc$base_facets)) {
      fnm <- enc$base_facets[i]
      other_id <- all(vapply(scale$flat_facets[setdiff(enc$base_facets, fnm)],
                             function(m) all(abs(m) <= 1e-8), logical(1)))
      rows <- which(f$Facet == fnm)
      ix <- match(f$Level[rows], enc$facet_levels[[i]])
      B <- .mfrm_facet_basis(enc, i)[ix, , drop = FALSE]
      cols_i <- lay$facet_start[i] + seq_len(lay$facet_len[i])
      unid <- apply(abs(scale$flat_facets[[fnm]][ix, , drop = FALSE]), 1L, max) > 1e-8
      id_free <- !unid & !fixed_f[rows]
      if (any(id_free)) {
        if (se_ok) {
          V_i <- B[id_free, , drop = FALSE] %*% local_vcov[cols_i, cols_i, drop = FALSE] %*% t(B[id_free, , drop = FALSE])
          mse <- sqrt(pmax(0, diag(V_i)))
          inf_m <- f$InfitMnSq[rows[id_free]]
          f$ModelSE[rows[id_free]] <- mse
          f$RealSE[rows[id_free]] <- ifelse(is.finite(inf_m), mse * sqrt(pmax(1, inf_m)), mse)
          f$InferenceStatus[rows[id_free]] <- "ready"
          f$InferenceReason[rows[id_free]] <- ""
        } else {
          f$ModelSE[rows[id_free]] <- f$RealSE[rows[id_free]] <- NA_real_
          f$InferenceStatus[rows[id_free]] <- "review_required"
          f$InferenceReason[rows[id_free]] <- paste(extra_reasons, collapse = "; ")
        }
        if (!other_id) f$FairM[rows[id_free]] <- NA_real_
      }
      fix_rows <- rows[!unid & fixed_f[rows]]
      if (length(fix_rows)) {
        f$ModelSE[fix_rows] <- f$RealSE[fix_rows] <- NA_real_
        if (!other_id) f$FairM[fix_rows] <- NA_real_
        f$InferenceStatus[fix_rows] <- if (se_ok) "ready" else "review_required"
        f$InferenceReason[fix_rows] <- paste(c("fixed_by_design", extra_reasons), collapse = "; ")
      }
      bad_rows <- rows[unid]
      if (length(bad_rows)) {
        for (nm in c("Estimate", "ModelSE", "RealSE", "FairM", "FairZ")) f[[nm]][bad_rows] <- NA_real_
        f$InferenceStatus[bad_rows] <- "review_required"
        f$InferenceReason[bad_rows] <- paste(c("unidentified_location", "structural_nonidentification", extra_reasons), collapse = "; ")
      }
    }
    row_reasons <- .mfrm_row_scale_reasons(scale, enc$retained_data, enc, enc$step_group0)
    for (ip in seq_len(nrow(p))) {
      pr <- which(enc$person0 == (ip - 1L) & enc$weight > 0)
      if (!length(pr) || any(nzchar(row_reasons[pr]))) {
        if (!is.infinite(p$Estimate[ip])) p$Estimate[ip] <- NA_real_
        for (nm in c("ModelSE", "RealSE", "FairM", "FairZ")) p[[nm]][ip] <- NA_real_
        p$InferenceStatus[ip] <- "review_required"
        p$InferenceReason[ip] <- paste(c("unidentified_location", "structural_nonidentification", extra_reasons), collapse = "; ")
      } else {
        ext_i <- .mfrm_extreme_person(fit)[ip]
        if (ext_i || !is.finite(p$Estimate[ip])) {
          p$ModelSE[ip] <- p$RealSE[ip] <- NA_real_
          p$InferenceStatus[ip] <- "review_required"
          p_rsn <- if (ext_i) "extreme_person_score" else "nonfinite_person_measure"
          p$InferenceReason[ip] <- paste(c(p_rsn, extra_reasons), collapse = "; ")
        } else {
          if (!all_facets_id) p$FairM[ip] <- NA_real_
          if (se_ok) {
            p$InferenceStatus[ip] <- "ready"
            p$InferenceReason[ip] <- ""
          } else {
            p$ModelSE[ip] <- p$RealSE[ip] <- NA_real_
            p$InferenceStatus[ip] <- "review_required"
            p$InferenceReason[ip] <- paste(extra_reasons, collapse = "; ")
          }
        }
      }
    }
    return(elements(p, f))
  }

  p$ModelSE <- p$RealSE <- f$ModelSE <- f$RealSE <- NA_real_
  if (!isTRUE(scale$ready)) {
    inf_p <- is.infinite(p$Estimate)
    p$Estimate[!inf_p] <- NA_real_
    p$FairM[] <- p$FairZ[] <- NA_real_
    ext_p <- .mfrm_extreme_person(fit)
    if (any(ext_p)) p$InferenceReason[ext_p] <- paste(c("extreme_person_score", ready$reason_codes), collapse = "; ")
    keep_fixed <- fixed_f & !("unmatched_anchor" %in% ready$reason_codes) & !("factor_score_input" %in% ready$reason_codes)
    for (nm in c("FairM", "FairZ")) f[[nm]][] <- NA_real_
    f$Estimate[!keep_fixed] <- NA_real_
    if (any(keep_fixed)) {
      f$InferenceReason[keep_fixed] <- paste(c("fixed_by_design", ready$reason_codes), collapse = "; ")
    }
    for (i in seq_along(enc$base_facets)) {
      fnm <- enc$base_facets[i]
      rows <- which(f$Facet == fnm & !keep_fixed)
      if (!length(rows)) next
      ray <- scale$facet_ray[[fnm]][as.character(f$Level[rows])]
      hit_mle <- rows[ray == "no_finite_calibration_mle"]
      if (length(hit_mle))
        f$InferenceReason[hit_mle] <- paste(c("no_finite_location_mle", ready$reason_codes), collapse = "; ")
      hit_unid <- rows[ray == "unidentified_calibration_scale"]
      if (length(hit_unid))
        f$InferenceReason[hit_unid] <- paste(c("unidentified_location", ready$reason_codes), collapse = "; ")
    }
  }
  elements(p, f)
}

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
#' @param tolerance Optional practical tolerance in logits. Supply a nonnegative half-width or a lower and upper limit containing zero.
#' @param criterion_contrasts Optional signed main-effect contrasts as in [mfrm_contrasts()].
#' @param criterion_facet Facet supplying the main-effect contrasts.
#' @param study_id Optional study identifier.
#' @param level Confidence level for main-effect intervals.
#' @param se_type Covariance basis for main effects.
#' @param response_id Optional performance identifier forwarded to [mfrm_contrasts()].
#' @return The workbook path, invisibly.
#' @details Table 7 includes persons and non-person facet elements in logits,
#'   Fair averages on the rubric scale, and element inference status and reasons;
#'   non-identified or separated measures and SEs are withheld as blank cells.
#'   The sheet records the estimator and person scoring method. Tables 13 and 14 use the local fixed-calibration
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
                                 interaction_facets = NULL, p_adjust = "holm",
                                 criterion_contrasts = NULL, criterion_facet = "Criterion",
                                 study_id = NA_character_, level = 0.95, se_type = "model",
                                 response_id = NULL, tolerance = NULL) {
  .mfrm_validate_fit(fit)
  if (!is.null(tolerance) && is.null(criterion_contrasts)) stop("Supply criterion_contrasts with tolerance.", call. = FALSE)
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
  readiness <- .mfrm_readiness(fit)
  element <- c(ObsCount = "Rating count (weighted)", ObsAvg = "Observed average", labels(7))
  elements <- .mfrm_table7_elements(fit, names(element))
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
    "Table 7 - Measures" = select(elements, c(Facet = "Facet", Level = "Element", Sign = "Sign", element, status)),
    "Table 13 - Local bias" = select(bias$table, cell),
    "Table 14 - Pairwise bias" = select(bias$pairwise, pair))
  t7_note <- sprintf("%s / %s calibration. Person scoring: %s. Measures and SEs in logits.",
                     fit$model, fit$method, fit$score_method)
  if (!isTRUE(readiness$ready)) {
    t7_note <- paste(t7_note, sprintf("Inference readiness: %s (%s).",
      readiness$status, paste(readiness$reason_codes, collapse = ", ")))
  }
  notes <- c(t7_note,
             "One target in one context. Bias size is a logit shift. Obs-Exp Average is in rubric points.",
             "Same target across two contexts. Contrast = measure 1 minus measure 2, in logits.")
  if (!is.null(criterion_contrasts)) {
    main <- mfrm_contrasts(fit, criterion_contrasts, criterion_facet, study_id, level, se_type, response_id = response_id, tolerance = tolerance)
    sheets <- c(sheets, .mfrm_contrast_tables(main))
    notes <- c(notes, "Signed contrasts of calibrated main-effect locations (logits).",
               "Signed weight for each contrast and calibrated facet level.",
               "Joint sampling covariance of main-effect contrasts (squared logits).",
               "Counts and scale specification for the retained calibration.",
               "Retained rating rows per level of the contrasted facet.",
               "Fitted category thresholds on each ladder.",
               if (NROW(main$overlap)) "Retained ratings by person and contrast side on shared performances.",
               if (NROW(main$anchors$individual)) "Element anchor values and application status.",
               if (NROW(main$anchors$group)) "Group anchor values and application status.")
  }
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
