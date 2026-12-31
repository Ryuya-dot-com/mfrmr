# Each document numbers only the tables actually written. Repeat a stable
# identifier when splitting wide tables, including when the first field repeats.
.mfrm_docx_writer <- function(digits, prefix = "Table ") {
  number <- 0L
  function(doc, heading, table, note = NULL) {
    if (NROW(table) == 0L) return(doc)
    number <<- number + 1L
    table <- .mfrm_report_probabilities(as.data.frame(table), digits)
    page <- officer::docx_dim(doc)
    # Allow for rounding each column to integer twips in Word.
    available <- unname(page$page["width"] - sum(page$margins[c("left", "right")])) - .01
    capacity <- max(2L, floor(available / .85))
    if (ncol(table) > capacity) {
      keys <- intersect(c("Level", "InputRow", "Criterion", "Facet", "Person", "Rater"), names(table))
      keys <- keys[vapply(table[keys], function(x) !anyNA(x) && !anyDuplicated(x), logical(1))]
      if (length(keys)) {
        key_idx <- match(keys[1L], names(table))
        table <- table[c(key_idx, setdiff(seq_along(table), key_idx))]
      } else if (nrow(table) > 1L && (anyNA(table[[1L]]) || anyDuplicated(table[[1L]]) || !is.character(table[[1L]]))) {
        key <- tail(make.unique(c(names(table), "Row")), 1L)
        table <- cbind(stats::setNames(data.frame(seq_len(nrow(table))), key), table)
      }
    }
    cols <- seq_len(ncol(table))[-1L]
    blocks <- if (length(cols)) split(cols, ceiling(seq_along(cols) / (capacity - 1L))) else list(integer())
    for (i in seq_along(blocks)) {
      part <- table[c(1L, blocks[[i]])]
      decimal <- which(vapply(part, is.double, logical(1)) & vapply(part, is.numeric, logical(1)))
      part[decimal] <- lapply(part[decimal], .mfrm_report_number, digits = digits)
      label <- paste0(prefix, number)
      if (length(blocks) > 1L)
        label <- sprintf("%s (part %d of %d)", label, i, length(blocks))
      doc <- officer::body_add_fpar(doc, officer::fpar(
        officer::ftext(label, officer::fp_text(bold = TRUE, font.size = 11)),
        fp_p = officer::fp_par(keep_with_next = TRUE, padding.top = 8)))
      doc <- officer::body_add_fpar(doc, officer::fpar(
        officer::ftext(heading, officer::fp_text(italic = TRUE, font.size = 11)),
        fp_p = officer::fp_par(keep_with_next = TRUE, padding.bottom = 4)))
      if (requireNamespace("flextable", quietly = TRUE)) {
        ft <- flextable::theme_booktabs(flextable::flextable(part))
        if (length(decimal)) ft <- flextable::align(ft, j = decimal, align = "right", part = "body")
        headers <- names(part)
        long <- nchar(headers) > 9L & !headers %in% c("CalibrationRow", "PostInfitMnSq", "PostInfitZSTD")
        headers[long] <- gsub("([a-z])([A-Z])", "\\1 \\2", headers[long])
        ft <- flextable::set_header_labels(ft, values = stats::setNames(headers, names(part)))
        ft <- flextable::fontsize(ft, size = 10, part = "all")
        ft <- flextable::keep_with_next(ft, part = "header")
        widths <- flextable::dim_pretty(ft)$widths
        if (identical(heading, "Reproducibility manifest")) {
          widths <- available * c(1/3, 2/3)
        } else if (identical(heading, "DFF review by rater") && ncol(part) == 4L) {
          widths <- available * c(.12, .21, .32, .35)
        } else if (sum(widths) > available) {
          # Leave room for short numeric columns even next to long notes.
          floor_width <- min(.7, available / length(widths))
          widths <- floor_width + (available - floor_width * length(widths)) * widths / sum(widths)
        }
        doc <- flextable::body_add_flextable(doc, flextable::width(ft, width = widths), split = FALSE)
      } else {
        doc <- officer::body_add_table(doc, value = part, style = NULL)
      }
    }
    if (!is.null(note) && length(note) && nzchar(note[1L])) {
      doc <- officer::body_add_fpar(doc, officer::fpar(
        officer::ftext("Note. ", officer::fp_text(italic = TRUE, font.size = 10)),
        officer::ftext(note[1L], officer::fp_text(font.size = 10))))
    }
    doc
  }
}

# Show the original values only when a rounded value could change the decision.
.mfrm_infit_rounding_note <- function(raters, basis, bounds, limit, digits) {
  selected <- .mfrm_on_fit_basis(raters, basis)
  m <- selected$InfitMnSq
  z <- selected$InfitZSTD
  if (is.null(m) || is.null(z)) return(NULL)
  side <- function(x) (x > bounds[2L]) - (x < bounds[1L])
  changed <- is.finite(m) & (side(m) != side(round(m, digits)) |
    (side(m) != 0 & is.finite(z) & ((abs(z) >= limit) != (abs(round(z, digits)) >= limit))))
  if (!any(changed)) return(NULL)
  sprintf("Rater %s before rounding (screening values) Infit MnSq = %s, ZSTD = %s.",
          raters$Level[changed], .mfrm_screen_number(m[changed]), .mfrm_screen_number(z[changed]))
}

.mfrm_location_note <- function(raters) {
  paste("The location screen uses distance from the unweighted mean of finite rater locations, including fixed raters.",
        "The distance must exceed both 1 logit and twice the sample SD. Fit flags and unresolved screens take priority.",
        if (sum(is.finite(raters$Estimate)) <= 5L) "With five or fewer finite locations this rule cannot flag a rater (location screen not applicable); use mfrm_contrasts() for planned comparisons."
        else "Interpret location flags relative to this panel.")
}

.mfrm_rater_card <- function(wf, rater, criterion_facet, max_cases, digits = 3L) {
  if (!is.character(rater) || length(rater) != 1L || is.na(rater) || !nzchar(rater))
    stop("rater must be one nonempty rater ID.", call. = FALSE)
  sp <- wf$spec
  rt <- wf$diagnostics$raters
  selected <- match(rater, rt$Level)
  if (is.na(selected)) stop("Run step_mfrm_diagnose() and supply a known rater ID.", call. = FALSE)
  rx <- .mfrm_observed_facet_report(wf$fit$encoding, rt)[selected, , drop = FALSE]
  readiness <- .mfrm_readiness(wf$fit)
  ready <- readiness$ready
  # Use the same eligibility and component as the workflow screen. A local
  # screen does not authorize overall ranks, Fair(M), or residual inference.
  local <- !ready && identical(wf$diagnostics$readiness_scope, "partial") &&
    isTRUE(rx$LocationScreenStatus != "review_required") && is.finite(rx$ComponentId)
  screened <- ready || local
  rating_rows <- wf$diagnostics$observations
  obs <- rating_rows[as.character(rating_rows[[sp$rater_facet]]) == rater, , drop = FALSE]
  cmp <- as.character(rt$Level[is.finite(rt$Estimate)])
  pos_orient <- ("Sign" %in% names(rx)) && is.finite(rx$Sign[1L]) && (rx$Sign[1L] > 0)
  varying <- sp$rater_facet %in% .mfrm_varying_facets(wf$fit)
  sev_all <- if (pos_orient) -rt$Estimate else rt$Estimate
  sev_sel <- if (pos_orient) -rx$Estimate else rx$Estimate
  severity_rank <- if (!varying && ready && isTRUE(wf$connectivity$rater_linkage$n_components == 1L) && rater %in% cmp)
    1 + sum(sev_all[rt$Level %in% cmp] < sev_sel)
  severity <- data.frame(SeverityLogit = rx$Estimate, ModelSE = rx$ModelSE, RealSE = rx$RealSE,
                         RankFromLeastSevere = severity_rank %||% NA_real_,
                         RatersInRanking = if (length(severity_rank)) length(cmp) else NA_integer_)
  if (pos_orient) names(severity)[1L] <- "LeniencyLogit"
  if (varying) {
    severity <- severity[1:3]
    names(severity)[1L] <- "RaterLocation"
  }
  fit_basis <- wf$diagnostics$fit_method
  if (is.null(fit_basis))
    stop("Run step_mfrm_diagnose() with the original fit_method before producing a rater card.", call. = FALSE)
  has_post <- ("PostInfitMnSq" %in% names(rx)) && (identical(fit_basis, "posterior") || is.finite(rx$PostInfitMnSq[1L]))
  audit <- data.frame(
    RatingRows = rx$RatingRows,
    Persons = length(unique(obs[[sp$person]])),
    WeightSum = rx$ObsCount,
    ObservedAverage = rx$ObsAvg,
    DiagnosticWeight = rx$DiagnosticWeight,
    DiagnosticObsAvg = rx$DiagnosticObsAvg,
    FairM = rx$FairM,
    FitBasis = fit_basis,
    stringsAsFactors = FALSE
  )
  if (has_post) {
    plugin <- .mfrm_on_fit_basis(rx, "plugin")
    for (metric in .mfrm_fit_metrics) {
      audit[[paste0("Plugin", metric)]] <- plugin[[metric]]
      audit[[paste0("Post", metric)]] <- rx[[paste0("Post", metric)]]
    }
  } else {
    audit[.mfrm_fit_metrics] <- rx[.mfrm_fit_metrics]
  }
  orient_note <- if (varying) {
    .mfrm_location_guidance(wf$fit)
  } else if (pos_orient) {
    "Positive-facet orientation (Sign = +1): higher estimates indicate more lenient scoring (higher expected scores when other fitted effects are fixed). RankFromLeastSevere orders from most lenient to strictest."
  } else {
    "Higher severity implies lower expected scores when other fitted effects are fixed. The comparison panel uses the observed rating network."
  }
  mnsq_r <- wf$diagnostics$mnsq_range
  z_lim <- wf$diagnostics$zstd_limit
  rule_note <- sprintf(
    "Fit rule: %s Infit MnSq outside %s with |ZSTD| >= %s (calibration: %s, primary person score: %s; RealSE uses plug-in Infit MnSq).",
    if (identical(fit_basis, "posterior")) "posterior-integrated" else "plug-in",
    .mfrm_screen_band(mnsq_r), .mfrm_screen_number(z_lim, 1L), wf$fit$method, .mfrm_person_scoring_label(wf$fit)
  )
  active_z <- rx$InfitZSTD[1L]
  z_unavail_note <- if (screened && !is.finite(active_z)) {
    if (rx$DiagnosticFlag %in% "Outside MnSq (ZSTD Unavailable)")
      "Active Infit ZSTD is unavailable. The joint fit decision is withheld."
    else if (rx$DiagnosticFlag %in% "Infit MnSq unavailable")
      "Active Infit MnSq and ZSTD are unavailable."
    else "Active Infit ZSTD is unavailable. Infit MnSq is within bounds, so the joint fit rule is not met."
  }
  dg <- wf$diagnostics
  dff <- .tidymfrm_dff_summary(dg)
  j <- match(rater, dff$review$Level)
  group_notes <- NULL
  if (!is.na(j)) {
    review <- dff$review[j, , drop = FALSE]
    method <- dff$overview$Method
    label <- switch(method, mh = "MH", logistic = "cumulative logit",
                    mml_lrt = "MML likelihood ratio", cml_lrt = "CML likelihood ratio",
                    raju_welch = "RajuSA-Welch", NULL)
    label <- paste(c("Group comparison", label), collapse = " ")
    group_notes <- c(paste(label, "-", review$Decision), review$Evidence, review$NextCheck)
    if (dff$screening$Status[j] %in% c("flagged", "not_flagged", "tested")) {
      if (isTRUE(dff$screening$RepeatedWithinPerson[j]))
        group_notes <- c(group_notes, .mfrm_dff_dependence_note(dff$overview))
      group_notes <- c(group_notes, .mfrm_dff_matching_note(dff$overview))
    }
  }
  header_note <- if (length(group_notes)) {
    paste("Rater:", rater, "| Fit and severity screen -", rx$DiagnosticFlag)
  } else {
    paste("Rater:", rater, "|", rx$DiagnosticFlag)
  }
  notes <- c(header_note, .mfrm_fair_report_note, .mfrm_jml_panel_note(wf$fit),
             paste("Recommended review:", rx$RecommendedAction),
             group_notes,
             if (screened) rule_note,
             .mfrm_residual_note(.tidymfrm_obs_col(obs, "UnexpectedFlag")),
             if (!ready) "Use residuals only to review this provisional calibration.",
             if (screened) .mfrm_infit_rounding_note(rx, fit_basis, mnsq_r, z_lim, digits),
             if (ready) .mfrm_location_note(rt),
             z_unavail_note,
             if (ready) orient_note else if (local)
               sprintf(paste("Local screening applies only within component %d.",
                             "The full calibration remains under review. Overall severity, rank and Fair(M) are withheld."),
                       rx$ComponentId) else
               "Report the observed ratings only. Severity and model fit are on hold pending calibration review.")

  possible <- setdiff(sp$facets, sp$rater_facet)
  if (!is.null(criterion_facet) && (length(criterion_facet) != 1L || !criterion_facet %in% possible))
    stop("criterion_facet must select a non-rater facet.", call. = FALSE)
  if (is.null(criterion_facet))
    criterion_facet <- if (length(possible) == 1L) possible else if ("Criterion" %in% possible) "Criterion"
  center_rows <- if (is.null(criterion_facet)) list(All = seq_len(nrow(obs))) else
    split(seq_len(nrow(obs)), as.character(obs[[criterion_facet]]))
  center <- do.call(rbind, lapply(names(center_rows), function(level) {
    z <- obs[center_rows[[level]], , drop = FALSE]
    attr(z, "metric_cols") <- attr(obs, "metric_cols", exact = TRUE)
    spread <- .mfrm_score_spread(.tidymfrm_obs_col(z, "Observed"),
                                 .tidymfrm_obs_col(z, "Expected"), z[[sp$person]], ready)
    data.frame(Criterion = level, ResidualExpectedCorrelation = spread$ResidualExpectedCorrelation,
      Persons = spread$CorrelationPersons, RatingRows = spread$CorrelationRows,
      Status = spread$Status, SDScore = spread$SDScore)
  }))
  rownames(center) <- NULL
  halo <- NULL
  if (!is.null(criterion_facet)) {
    criterion <- as.character(obs[[criterion_facet]])
    contexts <- c(sp$person, setdiff(sp$facets, c(sp$rater_facet, criterion_facet)))
    if (!is.null(sp$occasion) && !sp$occasion %in% contexts) {
      obs[[sp$occasion]] <- wf$data[[sp$occasion]][.tidymfrm_obs_col(obs, ".row_id")]
      contexts <- c(contexts, sp$occasion)
    }
    mc_obs <- attr(obs, "metric_cols", exact = TRUE)
    rows <- which(stats::complete.cases(obs[c(contexts, criterion_facet)]))
    key <- .mfrm_mvgt_group(lapply(obs[rows, contexts, drop = FALSE], factor))
    obs <- obs[rows, , drop = FALSE]
    attr(obs, "metric_cols") <- mc_obs
    obs_std <- .tidymfrm_obs_col(obs, "StdResidual")
    obs_val <- .tidymfrm_obs_col(obs, "Observed")
    criterion <- criterion[rows]
    if (length(unique(criterion)) >= 2L) {
      pairs <- utils::combn(unique(criterion), 2L)
      halo <- do.call(rbind, lapply(seq_len(ncol(pairs)), function(i) {
        ia <- which(criterion == pairs[1L, i])
        ib <- which(criterion == pairs[2L, i])
        ka <- key[ia]; kb <- key[ib]
        shared <- intersect(ka, kb)
        ambiguous <- anyDuplicated(ka[ka %in% shared]) || anyDuplicated(kb[kb %in% shared])
        a <- ia[match(shared, ka)]; b <- ib[match(shared, kb)]
        ok <- is.finite(obs_std[a]) & is.finite(obs_std[b])
        paired_constant <- length(unique(obs_val[a][ok])) < 2L ||
          length(unique(obs_val[b][ok])) < 2L
        value <- if (!ambiguous && !paired_constant)
          .mfrm_screen_correlation(obs_std[a], obs_std[b], obs[[sp$person]][a], ready) else NA_real_
        data.frame(CriterionA = pairs[1L, i], CriterionB = pairs[2L, i],
                   MatchedPersons = length(unique(obs[[sp$person]][a][ok])),
                   ResidualCorrelation = value,
                   Status = if (ambiguous) "ambiguous_repeated_context" else
                     if (!any(ok)) "no_matched_scores" else
                     if (paired_constant) "no_observed_score_variation" else
                     if (is.finite(value)) "descriptive" else "unavailable")
      }))
    }
  }
  notes <- c(notes, .mfrm_fixed_population(wf$fit)$note,
    "Residual versus expected-score correlations are descriptive within each criterion. Negative values may reflect score compression, model misfit or conditioning on estimated person scores; they do not establish central tendency. The baseline can have either sign. Check assignment and score spread on shared performances.",
    "Criterion-pair residual correlations are descriptive. Their null baseline depends on the fitted model, person scoring and rating design and can be negative. Neither a zero cutoff nor -1/(K-1) is calibrated here. Halo claims require a design-matched reference and review of shared performance features and model misfit.",
    if (is.null(criterion_facet)) "No criterion facet was selected; the central-tendency table pools scores and may confound criterion difficulty with compression.",
    if (is.null(halo)) "Matched criterion pairs are unavailable for a halo screen.")
  cases <- wf$diagnostics$unexpected
  mc_cases <- attr(wf$diagnostics$observations, "metric_cols", exact = TRUE)
  cases <- cases[as.character(cases[[sp$rater_facet]]) == rater, , drop = FALSE]
  attr(cases, "metric_cols") <- mc_cases
  m_cols <- vapply(c("Observed", "Expected", "StdResidual"), function(k) .tidymfrm_obs_col_name(cases, k), character(1))
  cases <- .tidymfrm_case_rows(cases, c(possible, m_cols), max_cases)

  enc_fit <- wf$fit$encoding
  cat_levels <- .mfrm_rating_values(enc_fit)
  level_ids <- function(col) enc_fit$facet_levels[[col]][enc_fit$facet_mat0[, match(col, enc_fit$base_facets)] + 1L]
  retained <- which(level_ids(sp$rater_facet) == rater)
  usage_groups <- if (is.null(criterion_facet)) list(All = retained) else
    split(retained, level_ids(criterion_facet)[retained])
  cat_usage <- do.call(rbind, lapply(names(usage_groups), function(g_lbl) {
    idx_g <- usage_groups[[g_lbl]]
    sc_g <- cat_levels[enc_fit$score0[idx_g] + 1L]
    allowed <- .mfrm_allowed_grades(length(cat_levels), unique(enc_fit$step_group0[idx_g] + 1L),
                                    enc_fit$step_cat_min, enc_fit$step_cat_max)
    allow_min <- min(cat_levels[allowed])
    allow_max <- max(cat_levels[allowed])
    cnts <- tabulate(match(sc_g, cat_levels), nbins = length(cat_levels))
    cnts[!allowed] <- NA_integer_
    cnt_df <- as.data.frame(as.list(stats::setNames(cnts, paste0("Cat_", cat_levels))),
                            stringsAsFactors = FALSE, check.names = FALSE)
    cbind(
      data.frame(
        Criterion = g_lbl,
        AllowedMin = allow_min,
        AllowedMax = allow_max,
        RatingRows = sum(is.finite(sc_g)),
        stringsAsFactors = FALSE
      ),
      cnt_df
    )
  }))
  rownames(cat_usage) <- NULL
  if (anyNA(cat_usage)) notes <- c(notes, "In the category table a zero means allowed but unused. Missing counts mark grades outside the assigned rubric.")

  if (!ready) {
    if (identical(readiness$reason_codes, "nonunit_observation_weights_inference_unvalidated")) {
      severity <- severity[1L]
      notes <- c(notes, "The weighted location is descriptive only. Its uncertainty and rank are unavailable.")
    } else severity <- NULL
    audit$FairM <- NULL
  }
  usage <- .mfrm_category_use(wf$fit, sp$rater_facet)
  usage <- usage[usage$Rater == rater, , drop = FALSE]
  if (!is.null(wf$fit[["direction"]])) {
    if (!is.null(severity)) {
      names(severity)[1L] <- "RaterLocation"
      names(severity)[names(severity) == "RankFromLeastSevere"] <- "RankFromHighestExpectedRating"
    }
    notes <- sub("Fit and severity screen", "Fit and location screen", setdiff(notes, orient_note), fixed = TRUE)
    notes <- c(.mfrm_workflow_direction(wf), notes)
  }
  list(notes = c(notes, .mfrm_use_note(usage)), tables = list("Rater location and comparison panel" = severity,
       "Category use by rater" = usage,
       "Rater fit and observed rubric scores" = audit,
       "Category usage by criterion" = cat_usage,
       "Central tendency screen" = center,
       "Criterion halo screen" = halo, "Largest unexpected ratings" = cases))
}

.mfrm_render_rater_card <- function(wf, rater, criterion_facet, max_cases, format, file, title, digits,
                                    intervals = list(), style = "apa") {
  card <- .mfrm_rater_card(wf, rater, criterion_facet, max_cases, digits)
  card$tables <- c(intervals, card$tables)
  .mfrm_render_table_report(card$notes, card$tables, format, file, title, digits, style = style)
}

.mfrm_render_table_report <- function(notes, tables, format, file, title, digits, style = "apa") {
  if (identical(format, "docx")) {
    if (!requireNamespace("officer", quietly = TRUE)) stop("Install officer to export Word.", call. = FALSE)
    if (is.null(file) || !nzchar(file)) stop("Supply file for Word output.", call. = FALSE)
    doc <- officer::body_add_par(officer::read_docx(), title, style = "heading 1")
    if (identical(style, "apa")) {
      doc <- officer::body_add_par(doc, "Summary", style = "heading 2")
      for (line in notes) doc <- officer::body_add_par(doc, line)
      doc <- officer::body_add_par(doc, "Results", style = "heading 2")
      add_table <- .mfrm_docx_writer(digits, prefix = "Table ")
      for (heading in names(tables)) {
        doc <- add_table(doc, heading, .mfrm_apa_rename_cols(digits, tables[[heading]]))
      }
    } else {
      for (line in notes) doc <- officer::body_add_par(doc, line)
      add_table <- .mfrm_docx_writer(digits)
      for (heading in names(tables)) doc <- add_table(doc, heading, tables[[heading]])
    }
    print(doc, target = file)
    return(invisible(file))
  }
  if (identical(style, "apa")) {
    lines <- c(paste("#", title), "", "## Method and Summary", "", paste0("- ", notes), "", "## Results", "")
    tbl_n <- 0L
    for (heading in names(tables)) {
      table <- tables[[heading]]
      if (NROW(table)) {
        tbl_n <- tbl_n + 1L
        lines <- c(
          lines,
          sprintf("**Table %d**", tbl_n), "",
          sprintf("*%s*", heading), "",
          .tidymfrm_fmt_df_md(.mfrm_apa_rename_cols(digits, table), digits), ""
        )
      }
    }
  } else {
    lines <- c(paste("#", title), "", paste0("- ", notes), "")
    for (heading in names(tables)) {
      table <- tables[[heading]]
      if (NROW(table)) lines <- c(lines, paste("##", heading), "", .tidymfrm_fmt_df_md(table, digits), "")
    }
  }
  report <- paste(lines, collapse = "\n")
  report <- if (identical(format, "html")) .tidymfrm_md_to_html(report, title, style = style) else
    .tidymfrm_escape_markdown_html(report)
  if (!is.null(file)) {
    con <- file(file, open = "wb", encoding = "UTF-8")
    on.exit(close(con), add = TRUE)
    writeLines(enc2utf8(report), con = con, useBytes = TRUE)
    attr(report, "file") <- file
    return(invisible(report))
  }
  report
}
