.mfrm_table7_elements <- function(fit, cols) {
  fit <- .mfrm_refresh_steps(fit)
  enc <- fit$encoding
  lay <- fit$xi_layout
  exact <- .mfrm_ordinary_jml(fit)
  audit <- if (exact) .mfrm_current_boundary(fit) else fit$boundary_audit
  ready <- .mfrm_readiness(fit)
  fit <- .mfrm_mask_gmfrm_fair(fit)
  scale <- .mfrm_scoring_scale_status(fit)
  p <- data.frame(Facet = fit$encoding$person_col, Level = fit$person$Person,
                  Sign = 1, fit$person[cols], check.names = FALSE)
  f <- data.frame(Facet = fit$facets$Facet, Level = fit$facets$Level,
                  Sign = fit$facets$Sign, fit$facets[cols], check.names = FALSE)
  p$InferenceStatus <- rep(ready$status, nrow(p))
  p$InferenceReason <- rep(paste(ready$reason_codes, collapse = "; "), nrow(p))
  f$InferenceStatus <- rep(ready$status, nrow(f))
  f$InferenceReason <- rep(paste(ready$reason_codes, collapse = "; "), nrow(f))
  fixed_f <- .mfrm_fixed_facet_rows(enc, f)

  # Preserve supplied locations even when structural estimates are withheld.
  elements <- function(p, f) {
    fixed <- which(is.finite(enc$person_anchor))
    if (length(fixed)) {
      p$Estimate[fixed] <- enc$person_anchor[fixed]
      p$ModelSE[fixed] <- p$RealSE[fixed] <- NA_real_
      p$InferenceReason[fixed] <- paste(c("fixed_by_design", ready$reason_codes), collapse = "; ")
    }
    unverified <- .mfrm_person_quadrature_blocked(fit)
    if (any(unverified)) {
      p[unverified, intersect(names(p), c("FairM", "FairZ", "ModelSE", "RealSE"))] <- NA_real_
      p$InferenceStatus[unverified] <- "review_required"
      p$InferenceReason[unverified] <- paste(c("person_quadrature_not_verified", ready$reason_codes), collapse = "; ")
    }
    p$Fixed <- seq_len(nrow(p)) %in% fixed
    f$Fixed <- fixed_f
    record <- .mfrm_record_reason(fit)
    if (nzchar(record)) {
      f$ModelSE[] <- f$RealSE[] <- NA_real_
      f$InferenceStatus[!fixed_f] <- "review_required"
      f$InferenceReason[!fixed_f] <- record
    }
    hold <- .mfrm_person_record_hold(fit)
    if (nzchar(hold)) {
      p$ModelSE[] <- p$RealSE[] <- NA_real_
      free <- !p$Fixed & p$InferenceStatus == "ready"
      p$InferenceStatus[free] <- "review_required"
      p$InferenceReason[free] <- hold
    }
    p$InferenceStatus[p$Fixed & p$InferenceStatus == "ready"] <- "fixed_by_design"
    f$InferenceStatus[f$Fixed & f$InferenceStatus == "ready"] <- "fixed_by_design"
    f$ModelSE[fixed_f] <- f$RealSE[fixed_f] <- NA_real_
    mark <- fixed_f & is.finite(f$Estimate) & !grepl("fixed_by_design", f$InferenceReason, fixed = TRUE)
    f$InferenceReason[mark] <- ifelse(nzchar(f$InferenceReason[mark]),
      paste("fixed_by_design", f$InferenceReason[mark], sep = "; "), "fixed_by_design")
    rbind(p, f)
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
    if (se_ok && is.null(local_vcov)) {
      se_ok <- FALSE
      extra_reasons <- "covariance_unavailable"
    }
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

#' Inspect or export FACETS-style measures and local bias tables
#'
#' Pass a fit or diagnostic result to `export_facets_tables()`. Start
#' with `format = "list"` to review the estimates, inference status and
#' reasons in Table 7. Use Table 13 for local departures and Table 14
#' for differences between contexts. The default writes an Excel workbook.
#' @param fit A calibration from [fit_mfrm()] or the result of [diagnose_mfrm()].
#'   Pass diagnostics to include Fit settings, Fit summary and Fit checks
#'   for all persons and facet levels using the selected limits and basis.
#' @param file Output workbook path. The default creates a temporary file.
#'   An existing file at the chosen path is replaced on successful export.
#' @param format Choose `"xlsx"` (default, requires **openxlsx**) or
#'   `"list"` (returns the mapped data frames directly without writing a file).
#' @param interaction_facets Target and context for the local bias analysis,
#'   as in [estimate_bias()]. By default each distinct non-person facet pair
#'   is screened with the earlier facet in the fitted order as target.
#'   Declared halo effects block tests even when the local shift is shown.
#' @param p_adjust Multiplicity adjustment from \ifelse{latex}{\code{stats::p.adjust()}}{\code{\link[stats:p.adjust]{stats::p.adjust()}}}. The
#'   default is Holm, applied separately to cells and to pairwise contrasts
#'   within each facet pair.
#' @param endpoint_adjustment Local endpoint correction for Tables 13 and 14.
#'   See [estimate_bias()]. The default keeps 0.3 weighted category-index points. Use
#'   `"facets"` for half the smallest active weight in each cell.
#' @param tolerance Practical tolerance in logits for `criterion_contrasts`.
#'   Supply a nonnegative half-width or limits containing zero.
#' @param criterion_contrasts Optional signed main-effect contrasts as in [mfrm_contrasts()].
#' @param criterion_facet Facet supplying the main-effect contrasts.
#' @param study_id Optional study identifier.
#' @param level Confidence level for main-effect intervals.
#' @param se_type Covariance basis for main effects.
#' @param response_id Optional performance identifier forwarded to [mfrm_contrasts()].
#' @param reference Optional data frame of reported statistics as in
#'   `summary()` for [diagnose_mfrm()].
#' @param leave_one_out Optional deletion unit as in [mfrm_contrasts()].
#'   Requires `criterion_contrasts`. The Contrast influence sheet has
#'   one row per contrast and eligible omission when available.
#' @param digits Decimal places for the rounding comparison only.
#'   Supplying a reference or specifying digits with a calibration also
#'   requests the diagnostic sheets, using the default diagnostic settings.
#' @return For `format = "xlsx"`, the workbook path invisibly. For
#'   `format = "list"`, a named list of data frames with `"notes"` and
#'   `"details"` attributes.
#' @details
#' \subsection{Checking the calibration}{
#'   Before comparing with FACETS, match the retained rows, model,
#'   estimator, rubric, anchor constraints, direction and handling of
#'   extreme scores. Matching column headings alone cannot verify agreement.
#'   Table 7 shows locations in logits and Fair averages in rubric points.
#'   Read each element's inference status and reason. For instance,
#'   non-identified or separated measures and SEs are withheld as blank cells.
#'   Fixed persons and facet levels are marked. Their supplied or constrained locations
#'   have blank SEs. The Table 7 note records the estimator and person scoring method.
#'   Table 7 uses plug-in fit statistics even when diagnostic sheets use
#'   posterior-integrated MML fit.
#'   Ordinary RSM and PCM JML also show retained, calibration and fit diagnostic row counts.
#' }
#' \subsection{Interpreting local differences}{
#'   Verify the target sign and cell status. For severity, a positive
#'   Table 14 contrast indicates stricter scoring in context 1. These
#'   calculations condition on the calibration and cannot establish
#'   the cause of a difference. For a difference between the main
#'   locations of two raters, use [mfrm_contrasts()] with their covariance.
#'
#'   Tables 13 and 14 give the effect of a positive shift on expected ratings.
#'   Table 13 includes active row counts, weighted score bounds and totals,
#'   the signed correction, and unused categories in the cell and applicable calibration ladders.
#'   Table 14 lists each source cell status, row count and weight sum, and the
#'   degrees of freedom before truncation. An unavailable local measure
#'   leaves the dependent contrast blank and the row gives the reason.
#'   Both use the local fixed-calibration
#'   screen and the FACETS RajuSA-Welch df convention for pairwise contrasts.
#'   The contrast uses the first context minus the second. Unadjusted and
#'   adjusted probabilities have separate headings. Each table counts available
#'   tests separately for each facet pair. Individual, unadjusted 95% t intervals
#'   use the displayed test degrees of freedom regardless of the confidence level
#'   selected for main effects. A single non-person
#'   facet produces empty bias sheets with headers.
#' }
#' \subsection{Checking missing results}{
#'   In Excel, unavailable
#'   numeric values appear as blanks and infinities as signed text. The list
#'   retains numeric `NA` and infinite values. Read `attr(tabs, "notes")`
#'   and `attr(tabs, "details")` for sheet annotations.
#' }
#' @seealso [estimate_bias()] for local cell calculations and
#'   [format_mfrm_table()] for selected results.
#' @examples
#' fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
#' checks <- diagnose_mfrm(fit, mnsq_range = c(0.50, 1.50))
#' # Inspect the tables and their conventions before writing a workbook.
#' tabs <- export_facets_tables(checks, format = "list", p_adjust = "holm", digits = 2)
#' attr(tabs, "notes", exact = TRUE)[1]
#' measures <- tabs[["Table 7 - Measures"]]
#' # Measure is in logits. Fair(M) is on the rubric scale.
#' head(measures[c("Facet", "Element", "Measure", "Fair(M) Average",
#'                 "Inference status", "Reason")])
#' pairs <- tabs[["Table 14 - Pairwise bias"]]
#' head(pairs[c("Target element", "Context 1", "Context 2", "Target Contrast",
#'              "pAdj (holm)", "Inference status")])
#' # A positive contrast places the target higher in the first context.
#' delta <- pairs[["Target measure 1"]] - pairs[["Target measure 2"]]
#' stopifnot(isTRUE(all.equal(pairs[["Target Contrast"]], delta)))
#' if (requireNamespace("openxlsx", quietly = TRUE)) {
#'   path <- export_facets_tables(checks, digits = 2)
#'   openxlsx::getSheetNames(path)
#'   unlink(path)
#' }
#' @export
export_facets_tables <- function(fit, file = tempfile(fileext = ".xlsx"), format = c("xlsx", "list"),
                                 interaction_facets = NULL, p_adjust = "holm",
                                 criterion_contrasts = NULL, criterion_facet = "Criterion",
                                 study_id = NA_character_, level = 0.95, se_type = "model",
                                 response_id = NULL, tolerance = NULL, reference = NULL, digits = 3L,
                                 leave_one_out = "none", endpoint_adjustment = c("fixed", "facets")) {
  endpoint_adjustment <- match.arg(endpoint_adjustment)
  if (!is.character(format) || length(format) < 1L || !format[1L] %in% c("xlsx", "list")) {
    stop("Choose format = 'xlsx' or 'list'.", call. = FALSE)
  }
  format <- format[1L]
  diagnostics <- NULL
  if (inherits(fit, "mfrm_diagnostics")) {
    diagnostics <- fit
    fit <- diagnostics$fit
  }
  .mfrm_validate_fit(fit)
  if (missing(criterion_facet)) .mfrm_contrast_target(fit, criterion_contrasts, "criterion_facet")
  if (!identical(leave_one_out, "none") && is.null(criterion_contrasts))
    stop("Supply criterion_contrasts with leave_one_out.", call. = FALSE)
  if (!is.null(tolerance) && is.null(criterion_contrasts)) stop("Supply criterion_contrasts with tolerance.", call. = FALSE)
  if (identical(format, "xlsx")) {
    if (!requireNamespace("openxlsx", quietly = TRUE))
      stop("Install openxlsx to write Excel workbooks.", call. = FALSE)
    if (!is.character(file) || length(file) != 1L || is.na(file) || !nzchar(file) ||
        !dir.exists(dirname(file)) || dir.exists(file))
      stop("Supply a workbook file path in an existing directory.", call. = FALSE)
  }
  p_adjust <- match.arg(p_adjust, stats::p.adjust.methods)
  if (is.null(diagnostics) && (!is.null(reference) || !missing(digits)))
    diagnostics <- diagnose_mfrm(fit)
  facets <- fit$encoding$base_facets
  if (!is.null(interaction_facets) && !identical(interaction_facets, "all") &&
      (length(interaction_facets) != 2L || anyDuplicated(interaction_facets) ||
       !all(interaction_facets %in% facets)))
    stop("Choose distinct fitted target and context facets.", call. = FALSE)

  guide <- .mfrm_output_guide("all")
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
                  df_method = "facets", p_adjust = p_adjust, endpoint_adjustment = endpoint_adjustment)

  status <- c(InferenceStatus = "Inference status", InferenceReason = "Reason")
  direction <- c(TargetSign = "Target sign", PositiveDirection = "Positive direction")
  inference <- c(Lower95 = "Lower 95% (unadjusted)", Upper95 = "Upper 95% (unadjusted)",
                 NTested = "Tests in facet pair")
  cell <- c(FacetA = "Target facet", LevelA = "Target element", FacetB = "Context facet",
            LevelB = "Context", direction, labels(13), inference, ActiveRows = "Active rating rows",
            ObsScore = "Observed weighted score", ExpScore = "Expected weighted score",
            Endpoint = "Observed endpoint", MinPossibleScore = "Minimum possible weighted score",
            MaxPossibleScore = "Maximum possible weighted score", ScoreAdjustment = "Signed adjustment",
            AdjustedScore = "Adjusted weighted score", AdjustmentRule = "Adjustment rule",
            UnusedCellCategories = "Unused categories in cell", UnusedLadderCategories = "Unused categories in calibration ladders",
            BaseMeasure = "Base measure", TargetMeasure = "Local target measure", CellStatus = "Cell status", status,
            MinActiveWeight = "Minimum active weight", CrossedExpected = "Correction crossed expected score")
  pair_terms <- labels(14)
  pair_terms <- pair_terms[names(pair_terms) != "Measure1"]
  pair <- c(TargetFacet = "Target facet", TargetLevel = "Target element", ContextFacet = "Context facet",
            Context1 = "Context 1", Context2 = "Context 2", direction, Measure1 = "Target measure 1",
            Measure2 = "Target measure 2", SE1 = "Target SE 1", SE2 = "Target SE 2",
            pair_terms, inference, TestType = "Test", dfUnrounded = "Unrounded d.f.",
            ActiveRows1 = "Active rating rows 1", Obs1 = "Weight sum 1",
            ActiveRows2 = "Active rating rows 2", Obs2 = "Weight sum 2",
            CellStatus1 = "Cell status 1", CellStatus2 = "Cell status 2", status,
            ScoreAdjustment1 = "Signed adjustment 1", ScoreAdjustment2 = "Signed adjustment 2",
            CrossedExpected1 = "Correction crossed expected score 1",
            CrossedExpected2 = "Correction crossed expected score 2")

  select <- function(x, headings) {
    if (!NROW(x)) {
      x <- as.data.frame(matrix(nrow = 0L, ncol = length(headings)))
    } else {
      x <- x[names(headings)]
    }
    stats::setNames(x, unname(headings))
  }
  sheets <- list(
    "Table 7 - Measures" = select(elements, c(Facet = "Facet", Level = "Element", Sign = "Sign", Fixed = "Fixed by design", element, status)),
    "Table 13 - Local bias" = select(bias$table, cell),
    "Table 14 - Pairwise bias" = select(bias$pairwise, pair))
  t7_note <- sprintf("%s / %s calibration. Person scoring: %s. Fixed locations have no estimated SE. Measures and SEs in logits.",
                     fit$model, fit$method, fit$score_method)
  t7_note <- paste(t7_note, sprintf("Calibration mfrmr %s, reader mfrmr %s.",
                                  .mfrm_calibration_version(fit), .mfrm_runtime()[["mfrmr"]]))
  if (identical(fit$method, "MML")) {
    t7_note <- paste(t7_note,
      "Infit/Outfit/ZSTD use plug-in person point estimates (FACETS Table 7 convention); summary(), tidy(), and diagnose_mfrm() default to posterior-integrated MML fit.")
  }
  if (!isTRUE(readiness$ready)) {
    t7_note <- paste(t7_note, sprintf("Inference readiness: %s (%s).",
      readiness$status, paste(readiness$reason_codes, collapse = ", ")))
  }
  notes <- c(t7_note,
             "Bias size is a logit shift. Target sign -1 corresponds to FACETS Bias=Difficulty, +1 to Bias=Ability. Obs-Exp Average is in rubric points.",
             "Contrast = target measure in context 1 minus context 2 (logits). Match the target facet direction in FACETS Positive=.")
  counts <- .mfrm_fit_overview(fit)
  count_note <- if (!is.null(counts$CalibrationRows))
    sprintf("Rating rows retained %d, calibration %d, fit diagnostics %d. Weighted counts sum diagnostic weights.",
            counts$N, counts$CalibrationRows, counts$FitDiagnosticRows) else
    "Weighted counts sum diagnostic weights."
  correction <- if (endpoint_adjustment == "facets")
    "Endpoint correction in category-index units is half the minimum active weight in each cell." else
    "Endpoint correction is 0.3 weighted category-index points toward the interior."
  details <- c(count_note,
    paste("Individual 95% t intervals. Tests count available cells per facet pair.", correction),
    "Individual 95% Welch t intervals. Tests count available contrasts per facet pair, separately from the cell tests.")
  if (any(bias$table$CrossedExpected %in% TRUE))
    notes[2:3] <- paste(notes[2:3], .mfrm_adjustment_note(bias$table))
  if (!is.null(criterion_contrasts)) {
    main <- mfrm_contrasts(fit, criterion_contrasts, criterion_facet, study_id, level, se_type, response_id = response_id, tolerance = tolerance, leave_one_out = leave_one_out)
    sheets <- c(sheets, .mfrm_contrast_tables(main))
    tab <- sheets[["Main facet contrasts"]]
    first <- intersect(c("Facet", "Contrast", "Decision", "Interpretation", "Estimate", "SE",
                         "Lower", "Upper", "ToleranceLower", "ToleranceUpper", "Status", "NextCheck"), names(tab))
    sheets[["Main facet contrasts"]] <- tab[c(first, setdiff(names(tab), first))]
    contrast_note <- "Signed contrasts in logits. Read Interpretation and NextCheck before acting."
    if (any(is.finite(tab[["NonuniqueValue"]])))
      contrast_note <- paste(contrast_note, "NonuniqueValue is arbitrary. Do not interpret its sign or size.")
    notes <- c(notes, contrast_note,
               "Signed weight for each contrast and calibrated facet level.",
               "Joint sampling covariance of main-effect contrasts (squared logits).",
               "Counts and scale specification for the retained calibration.",
               "Retained rating rows per level of the contrasted facet.",
               "Fitted category thresholds on each ladder.",
               if (NROW(main$overlap)) "Retained ratings by person and contrast side on shared performances.",
               if (NROW(main$influence)) "One omission per refit. Change is refit minus baseline in logits. Inspect status before comparing decisions.",
               if (NROW(main$anchors$individual)) "Element anchor values and application status.",
               if (NROW(main$anchors$group)) "Group anchor values and application status.")
  }
  if (!is.null(diagnostics)) {
    report <- summary(diagnostics, include_person = TRUE, reference = reference, digits = digits)
    sheets <- c(sheets, list("Fit settings" = report$fit_settings, "Fit summary" = report$fit_summary,
                             "Fit checks" = report$fit_checks))
    notes <- c(notes, "Table 7 uses plug-in fit. The diagnostic sheets use the basis below. Exact limits are inside.",
      "Flags count available statistics only. Disagreements count compared rows only.",
      "Flagged uses the original value. RoundedFlagged uses the displayed precision specified in Fit settings.")
  }
  if (identical(format, "list")) {
    attr(sheets, "notes") <- stats::setNames(notes, names(sheets))
    attr(sheets, "details") <- stats::setNames(details, names(sheets)[seq_along(details)])
    return(sheets)
  }
  wb <- openxlsx::createWorkbook()
  measure_style <- openxlsx::createStyle(numFmt = "0.000")
  probability_style <- openxlsx::createStyle(numFmt = "[<0.0001]0.00E+00;0.0000")
  for (i in seq_along(sheets)) {
    sheet <- names(sheets)[i]
    tab <- sheets[[i]]
    if (nrow(tab) > 1048573L) stop("Too many rows for Excel in ", sheet, ".", call. = FALSE)
    openxlsx::addWorksheet(wb, sheet)
    note <- if (nrow(tab)) notes[i] else paste(notes[i], "No eligible comparisons.")
    openxlsx::writeData(wb, sheet, note)
    if (ncol(tab) > 1L) openxlsx::mergeCells(wb, sheet, cols = seq_len(ncol(tab)), rows = 1)
    if (i <= length(details)) {
      openxlsx::writeData(wb, sheet, details[i], startRow = 2)
      if (ncol(tab) > 1L) openxlsx::mergeCells(wb, sheet, cols = seq_len(ncol(tab)), rows = 2)
    }
    numeric_columns <- which(vapply(tab, is.numeric, logical(1)))
    values <- tab
    for (j in numeric_columns) values[[j]][!is.finite(values[[j]])] <- NA_real_
    for (nm in intersect(c("Reason", "ComparisonReason"), names(values)))
      values[[nm]][values[[nm]] %in% ""] <- NA_character_
    openxlsx::writeData(wb, sheet, values, startRow = 3, keepNA = FALSE)
    if (nrow(tab) && !startsWith(sheet, "Fit ")) {
      rows <- seq_len(nrow(tab)) + 3L
      prob <- which(names(tab) %in% c("Prob. (unadjusted)", paste0("pAdj (", p_adjust, ")")))
      other <- which(names(tab) %in% c("Sign", "Target sign", "Rating count (weighted)", "Observd Count", "d.f.",
        "Tests in facet pair", "Active rating rows", "Active rating rows 1", "Active rating rows 2",
        "Weight sum 1", "Weight sum 2"))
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
    if (sheet == "Main facet contrasts" && nrow(tab)) {
      text_cols <- which(names(tab) %in% c("NextCheck", "Note"))
      openxlsx::setColWidths(wb, sheet, text_cols, widths = 56)
      openxlsx::addStyle(wb, sheet, openxlsx::createStyle(wrapText = TRUE), rows,
                         text_cols, gridExpand = TRUE, stack = TRUE)
    }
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
