# ==============================================================================
# Measurement reports and individual rater feedback
# Optional `flextable`, `kableExtra`, and `officer` exporters in `Suggests`
# ==============================================================================

# Format tested probabilities before rounding, and leave other statistics
# (including real zeros and predicted probabilities) on their own scales.
.mfrm_report_probabilities <- function(d, digits) {
  places <- max(3L, digits)
  for (nm in intersect(names(d), c("pValue", "pAdj", "p.value", "pAdjGlobal",
                                   "SandwichP", "SandwichPAdj", "NonUniformP"))) {
    p <- d[[nm]]
    if (!is.numeric(p) || any(!is.na(p) & (p < 0 | p > 1))) next
    label <- sub("^0[.]", ".", sprintf(paste0("%.", places, "f"), p))
    label[!is.na(p) & p < .001] <- "< .001"
    label[!is.na(p) & p < 1 & round(p, places) == 1] <- "> .999"
    label[is.na(p)] <- NA_character_
    d[[nm]] <- label
  }
  d
}

.tidymfrm_round_df <- function(df, digits = 3L) {
  d <- as.data.frame(df, stringsAsFactors = FALSE)
  d <- .mfrm_report_probabilities(d, digits)
  is_num <- vapply(d, function(col) is.numeric(col) && !is.integer(col), logical(1))
  d[is_num] <- lapply(d[is_num], round, digits = digits)
  d
}

# Format once at the requested number of decimal places. A second
# conversion via significant digits can silently truncate Word cells.
.mfrm_report_number <- function(v, digits) {
  ifelse(is.na(v), "NA",
         ifelse(!is.finite(v), as.character(v), sprintf(paste0("%.", digits, "f"), v)))
}

.tidymfrm_fmt_df_md <- function(df, digits = 3L) {
  if (is.null(df) || nrow(df) == 0L) return("No rows to display.")
  d <- as.data.frame(df, stringsAsFactors = FALSE)
  d <- .mfrm_report_probabilities(d, digits)
  fmt_col <- function(v) {
    if (is.logical(v)) return(ifelse(is.na(v), "NA", ifelse(v, "Yes", "No")))
    if (is.integer(v)) return(ifelse(is.na(v), "NA", as.character(v)))
    if (is.numeric(v)) return(.mfrm_report_number(v, digits))
    ifelse(is.na(v), "NA", as.character(v))
  }
  escape_cell <- function(x) vapply(x, function(value) {
    value <- gsub("[\r\n]+", " ", value)
    chars <- strsplit(value, "", fixed = TRUE)[[1L]]
    paste(ifelse(chars %in% c("\\", "|"), paste0("\\", chars), chars), collapse = "")
  }, character(1), USE.NAMES = FALSE)
  cols <- lapply(d, function(x) escape_cell(fmt_col(x)))
  hdr <- paste0("| ", paste(escape_cell(names(d)), collapse = " | "), " |")
  sep <- paste0("| ", paste(rep("---", ncol(d)), collapse = " | "), " |")
  rows <- vapply(seq_len(nrow(d)), function(i) {
    paste0("| ", paste(vapply(cols, `[`, character(1), i), collapse = " | "), " |")
  }, character(1))
  paste(c(hdr, sep, rows), collapse = "\n")
}

.tidymfrm_escape_html <- function(x) {
  x <- gsub("&", "&amp;", x, fixed = TRUE)
  x <- gsub("<", "&lt;", x, fixed = TRUE)
  x <- gsub(">", "&gt;", x, fixed = TRUE)
  gsub("\"", "&quot;", x, fixed = TRUE)
}

.tidymfrm_md_code <- function(x) {
  x <- gsub("[\r\n]+", " ", as.character(x))
  ticks <- regmatches(x, gregexpr("`+", x))[[1L]]
  fence <- strrep("`", if (length(ticks)) max(nchar(ticks)) + 1L else 1L)
  pad <- if (grepl("^`|`$", x) || (grepl("^ | $", x) && grepl("[^ ]", x))) " " else ""
  paste0(fence, pad, x, pad, fence)
}

.tidymfrm_escape_markdown_html <- function(x) {
  esc <- function(s) gsub("<", "&lt;", gsub("&", "&amp;", s, fixed = TRUE), fixed = TRUE)
  escape_line <- function(ln) {
    if (grepl("^\\|", ln)) return(esc(ln))
    m <- gregexpr("(?<!`)(`+)(?!`)[^\n]*?(?<!`)\\1(?!`)", ln, perl = TRUE)
    s <- regmatches(ln, m)[[1L]]
    if (!length(s)) return(esc(ln))
    p <- esc(regmatches(ln, m, invert = TRUE)[[1L]])
    paste0(paste0(p[-length(p)], s, collapse = ""), p[length(p)])
  }
  vapply(x, function(doc) {
    lines <- strsplit(doc, "\n", fixed = TRUE)[[1L]]
    if (!length(lines)) return("")
    paste(vapply(lines, escape_line, character(1), USE.NAMES = FALSE), collapse = "\n")
  }, character(1), USE.NAMES = FALSE)
}

.tidymfrm_md_table_cells <- function(line) {
  # An even run of backslashes leaves the following pipe as a delimiter.
  inside <- substr(line, 2L, nchar(line) - 1L)
  cells <- strsplit(inside, '(?<!\\\\)(?:\\\\\\\\)*\\K\\|', perl = TRUE)[[1L]]
  trimws(gsub('\\\\([\\\\|])', '\\1', cells, perl = TRUE))
}

.tidymfrm_md_to_html <- function(md_text, title, style = "apa") {
  lines <- strsplit(md_text, "\n", fixed = TRUE)[[1L]]
  out <- character(0)
  in_table <- FALSE
  in_list <- FALSE

  flush_list <- function() {
    if (in_list) {
      out <<- c(out, "</ul>")
      in_list <<- FALSE
    }
  }
  flush_table <- function() {
    if (in_table) {
      out <<- c(out, "</tbody></table>")
      in_table <<- FALSE
    }
  }

  fmt_text <- function(t) {
    s <- .tidymfrm_escape_html(t)
    s <- gsub("\\*\\*([^*]+)\\*\\*", "<strong>\\1</strong>", s, perl = TRUE)
    gsub("(?<!\\*)\\*([^*\\n]+)\\*(?!\\*)", "<em>\\1</em>", s, perl = TRUE)
  }
  fmt_code <- function(sp) {
    k <- attr(regexpr("^`+", sp), "match.length", exact = TRUE)
    inner <- substr(sp, k + 1L, nchar(sp) - k)
    if (nchar(inner) >= 2L && substr(inner, 1L, 1L) == " " &&
        substr(inner, nchar(inner), nchar(inner)) == " " && grepl("[^ ]", inner)) {
      inner <- substr(inner, 2L, nchar(inner) - 1L)
    }
    paste0("<code>", .tidymfrm_escape_html(inner), "</code>")
  }
  inline_fmt <- function(s) {
    m <- gregexpr("(?<!`)(`+)(?!`)[^\n]*?(?<!`)\\1(?!`)", s, perl = TRUE)
    codes <- regmatches(s, m)[[1L]]
    if (!length(codes)) return(fmt_text(s))
    parts <- vapply(regmatches(s, m, invert = TRUE)[[1L]], fmt_text, character(1), USE.NAMES = FALSE)
    codes_html <- vapply(codes, fmt_code, character(1), USE.NAMES = FALSE)
    paste0(paste0(parts[-length(parts)], codes_html, collapse = ""), parts[length(parts)])
  }

  i <- 1L
  n <- length(lines)
  while (i <= n) {
    ln <- lines[i]
    if (grepl("^\\|", ln)) {
      flush_list()
      cells <- .tidymfrm_md_table_cells(ln)
      if (!in_table) {
        out <- c(out, "<table><thead><tr>", paste0("<th>", vapply(cells, .tidymfrm_escape_html, character(1)), "</th>", collapse = ""), "</tr></thead><tbody>")
        in_table <- TRUE
        if (i + 1L <= n && grepl("^\\|\\s*---", lines[i + 1L])) i <- i + 1L
      } else {
        out <- c(out, "<tr>", paste0("<td>", vapply(cells, .tidymfrm_escape_html, character(1)), "</td>", collapse = ""), "</tr>")
      }
    } else {
      flush_table()
      if (grepl("^# ", ln)) {
        flush_list()
        out <- c(out, paste0("<h1>", inline_fmt(sub("^# ", "", ln)), "</h1>"))
      } else if (grepl("^## ", ln)) {
        flush_list()
        out <- c(out, paste0("<h2>", inline_fmt(sub("^## ", "", ln)), "</h2>"))
      } else if (grepl("^### ", ln)) {
        flush_list()
        out <- c(out, paste0("<h3>", inline_fmt(sub("^### ", "", ln)), "</h3>"))
      } else if (grepl("^- ", ln)) {
        if (!in_list) {
          out <- c(out, "<ul>")
          in_list <- TRUE
        }
        out <- c(out, paste0("<li>", inline_fmt(sub("^- ", "", ln)), "</li>"))
      } else if (grepl("^!\\[[^]]*\\]\\([^)]+\\)$", trimws(ln))) {
        flush_list()
        alt <- sub("^!\\[([^]]*)\\]\\(([^)]+)\\)$", "\\1", trimws(ln))
        src <- sub("^!\\[([^]]*)\\]\\(([^)]+)\\)$", "\\2", trimws(ln))
        out <- c(out, sprintf(
          "<figure class=\"mfrm-fig\"><img src=\"%s\" alt=\"%s\"></figure>",
          .tidymfrm_escape_html(src), .tidymfrm_escape_html(alt)
        ))
      } else if (grepl("^> ", ln)) {
        flush_list()
        out <- c(out, paste0("<blockquote>", inline_fmt(sub("^> ", "", ln)), "</blockquote>"))
      } else if (nzchar(trimws(ln))) {
        flush_list()
        out <- c(out, paste0("<p>", inline_fmt(ln), "</p>"))
      }
    }
    i <- i + 1L
  }
  flush_list()
  flush_table()

  css <- if (identical(style, "apa")) {
    paste(
      "body{font-family:'Times New Roman',Georgia,serif;max-width:900px;margin:2.2rem auto;padding:0 1.4rem;color:#111111;line-height:1.65;background:#ffffff;font-size:11pt;}",
      "h1{text-align:center;font-size:13pt;font-weight:bold;margin:0 0 1.2rem;border:none;}",
      "h2{text-align:center;font-size:12pt;font-weight:bold;margin:1.8rem 0 0.7rem;border:none;}",
      "h3{text-align:left;font-size:11pt;font-weight:bold;font-style:italic;margin:1.2rem 0 0.4rem;border:none;}",
      "p{margin:0.45rem 0;text-align:left;}",
      "table{border-collapse:collapse;width:100%;margin:0.5rem 0 0.4rem;font-size:9.5pt;border-top:2px solid #000000;border-bottom:2px solid #000000;}",
      "thead tr{border-bottom:1px solid #000000;}",
      "th,td{border:none;padding:0.32rem 0.5rem;text-align:left;overflow-wrap:anywhere;}",
      "th{background:transparent;font-weight:normal;vertical-align:bottom;}",
      "code{font-family:inherit;font-size:inherit;background:none;padding:0;}",
      "blockquote{margin:0.6rem 0;padding:0.3rem 0.9rem;border-left:2px solid #444444;color:#222222;font-size:10pt;}",
      "figure.mfrm-fig{margin:0.6rem 0 0.4rem;text-align:center;}",
      "figure.mfrm-fig img{max-width:100%;height:auto;}",
      sep = "\n"
    )
  } else {
    paste(
      "body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;max-width:960px;margin:2rem auto;padding:0 1.2rem;color:#1e293b;line-height:1.55;background:#ffffff;}",
      "h1,h2,h3{color:#0f172a;margin-top:1.6rem;}",
      "h1{border-bottom:2px solid #cbd5e1;padding-bottom:0.4rem;}",
      "h2{border-bottom:1px solid #e2e8f0;padding-bottom:0.25rem;}",
      "table{border-collapse:collapse;width:100%;margin:1rem 0;font-size:0.92rem;}",
      "th,td{border:1px solid #cbd5e1;padding:0.42rem 0.6rem;text-align:left;overflow-wrap:anywhere;}",
      "th{background:#f8fafc;font-weight:600;}",
      "code{background:#f1f5f9;padding:0.1rem 0.3rem;border-radius:3px;font-size:0.88em;}",
      "blockquote{border-left:4px solid #0072B2;background:#f8fafc;margin:1rem 0;padding:0.6rem 1rem;color:#334155;}",
      "figure.mfrm-fig{margin:0.9rem 0;text-align:center;}",
      "figure.mfrm-fig img{max-width:100%;height:auto;border:1px solid #e2e8f0;}",
      sep = "\n"
    )
  }

  paste0(
    "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n<title>",
    .tidymfrm_escape_html(title),
    "</title>\n<style>\n", css, "\n</style>\n</head>\n<body>\n",
    paste(out, collapse = "\n"),
    "\n</body>\n</html>\n"
  )
}

# Apply to a display copy only. Model diagnostics use their own denominator.
.mfrm_observed_facet_report <- function(enc, tb) {
  tb$DiagnosticWeight <- tb$ObsCount
  tb$DiagnosticObsAvg <- tb$ObsAvg
  tb$RatingRows <- integer(nrow(tb))
  for (facet in unique(as.character(tb$Facet))) {
    rows <- which(tb$Facet == facet)
    observed <- .mfrm_fair_observed(enc, tb$Level[rows], facet)
    tb[rows, names(observed)] <- observed
  }
  if (!is.null(enc$weight_col)) tb$WeightSum <- tb$ObsCount
  tb
}

.mfrm_fair_report_note <- paste(
  "Observed averages use all retained ratings with positive weight, including extreme scores.",
  "DiagnosticWeight and DiagnosticObsAvg refer to the subset used for fit statistics.",
  "Fair(M) is a model expectation under reference conditions."
)

.mfrm_fit_statistics_table <- function(fit, basis = "auto") {
  fm <- .mfrm_resolve_fit_method(fit$facets, fit$method, basis)
  fc <- .mfrm_on_fit_basis(.mfrm_report_facet_locations(fit), fm)
  fc <- .mfrm_observed_facet_report(fit$encoding, fc)
  cols <- c("Facet", "Level", "RatingRows", "ObsCount", "ObsAvg",
            "DiagnosticWeight", "DiagnosticObsAvg", "FairM", "Estimate",
            "FitBasis", .mfrm_fit_metrics)
  fc[, intersect(cols, names(fc)), drop = FALSE]
}

#' Prepare one results table for a report
#'
#' Choose a table from a model, workflow or diagnostic result. Use
#' `engine = "data.frame"` to inspect estimates, units and interval
#' status before formatting the table for a report. Even this option
#' rounds values. Use [tidy()] or the original results for decisions.
#' @param x A fitted `mfrm_fit`, named list of fitted models, `mfrm_diagnostics`,
#'   `mfrm_bias`, `mfrm_dff`, `mfrm_gtheory`, `mfrm_drift`, `tidymfrm` workflow,
#'   Fair Average or comparison result, or a data frame.
#' @param component For one fit, `facets` (default), `raters`, `persons`, `steps`,
#'   `slopes`, `population` (latent regression coefficients and SD), `explanatory`,
#'   `interactions`, `fit` (element Infit/Outfit statistics), `measures`,
#'   `reliability` (diagnostic separation/homogeneity summary), `unexpected`, or
#'   `glance`. For `mfrm_diagnostics`, defaults to `reliability` (also `measures` /
#'   `fit`, `unexpected`, `steps`, `slopes`). For `mfrm_bias`, defaults to `bias`
#'   (also `pairwise`, `glance`). For `mfrm_dff`, defaults to `dff`. For a named
#' list of fits, defaults to `comparison`. For a workflow, request
#'   `raters` for the diagnostic screen or `facets` (default) for all
#'   facet locations. A G-study supports `g_study` (default) and `d_study`.
#'   For drift, use `drift` (default) or `glance`. A DFF result also
#'   supports `pairwise` for multi-group follow-ups and `glance`.
#' @param engine Use `"markdown"` for a string, `"data.frame"` for a
#'   rounded table, `"kableExtra"` for HTML (requires **knitr** and
#'   **kableExtra**) or `"flextable"` for Office (requires **flextable**).
#' @param digits Number of decimal places, from 0 to 15 (default `3L`).
#'   Numeric `pValue`, `pAdj` and `p.value` columns use at least three
#'   places. Values below 0.001 are shown as less than .001.
#' @param se_type Fitted parameter tables use model SE by default.
#'   Fit-inflated real SE applies to facets and persons. Person-clustered
#'   sandwich SE applies to MML structural parameters.
#' @param level Interval level for tables supporting intervals (default
#'   `0.95`). Workflow parameter tables use the [tidy()] interval basis
#'   when `se_type` is omitted.
#' @param conf.level Deprecated alias for `level`.
#' @param nested Request a nested likelihood-ratio test in a multi-model comparison.
#' @return A Markdown string, data frame (with optional \code{"caption"} attribute),
#'   kableExtra object, or flextable object.
#' @details
#' \subsection{Counts and averages}{
#' For a fit or workflow with `component = "fit"`, `RatingRows` counts
#' positive-weight ratings. `ObsCount` sums their weights and `ObsAvg`
#' gives the corresponding original-scale mean. `DiagnosticWeight` and
#' `DiagnosticObsAvg` refer to the rows used for fit statistics. The
#' diagnostic object retains its diagnostic totals. See [fair_average_table()].
#' }
#' \subsection{Intervals and comparisons}{
#'   Estimates and intervals retain the fitted scale and sign. Slope intervals
#'   use log slopes and return to the fitted discrimination scale. EAP model intervals use posterior SD
#'   conditional on calibration. Real-SE intervals are descriptive. Fixed parameters,
#'   unsupported steps, missing intervals and withheld estimates have distinct statuses.
#'   Named model columns show `estimate (SE) [lower, upper]`. Parameter tables require
#'   matching observations and compatible coding and identification. Shared steps and
#'   facet-specific steps occupy separate rows. Comparison statistics and test eligibility
#'   follow [compare_mfrm()]. A parameter missing from a model is labelled explicitly.
#'   Check `interval_basis` and `fit_basis` separately. Use [mfrm_contrasts()]
#'   for a rater comparison with covariance.
#' }
#' @seealso [render_mfrm_report()] for a full report and [export_facets_tables()]
#'   for tables with FACETS column headings.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' wf <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                     rating_min = 1, rating_max = 4)
#' # With the default sign a larger location means a stricter rater.
#' # The interval uses the model SE. Infit describes response patterns.
#' tab <- format_mfrm_table(wf, "raters", engine = "data.frame", se_type = "model")
#' keep <- c("term", "estimate", "interval_basis", "conf.low", "conf.high",
#'           "inference_status", "fit_basis", "infit_mnsq")
#' cat(format_mfrm_table(tab[keep], engine = "markdown"), "\n")
#' # Save the unrounded values for further calculations.
#' raw <- tidy(wf, "raters", se_type = "model")
#' stopifnot(isTRUE(all.equal(tab$estimate, round(raw$estimate, 3))))
#' # Shared step offsets are in logits. They describe category transitions.
#' cat(format_mfrm_table(wf$fit, component = "steps"), "\n")
#' @export
format_mfrm_table <- function(x,
                              component = c("raters", "facets", "persons", "steps", "slopes",
                                            "population", "explanatory", "interactions",
                                            "fit", "measures", "reliability", "unexpected", "glance",
                                            "bias", "pairwise",
                                            "g_study", "d_study", "dff", "drift", "comparison"),
                              engine = c("markdown", "data.frame", "kableExtra", "flextable"),
                              digits = 3L, se_type = c("model", "real", "sandwich"), level = 0.95, nested = FALSE,
                              conf.level = NULL) {
  level_supplied <- !missing(level)
  alias_supplied <- !missing(conf.level) && !is.null(conf.level)
  level <- .mfrm_resolve_level(level, conf.level, "conf.level",
    level_supplied = level_supplied, alias_supplied = alias_supplied)
  non_model_classes <- c("mfrm_fit", "tidymfrm", "mfrm_gtheory", "mfrm_diagnostics", "mfrm_bias",
                         "mfrm_dff", "mfrm_fair_average", "mfrm_comparison", "mfrm_drift",
                         "mfrm_multivariate_d_study", "mfrm_multivariate_d_comparison",
                         "mfrm_plan_comparison", "data.frame")
  models <- is.list(x) && !inherits(x, non_model_classes)
  comp_missing <- missing(component)
  if (comp_missing) {
    if (inherits(x, "tidymfrm")) .mfrm_facet_default_note()
    component <- if (models) "comparison" else
      if (inherits(x, c("mfrm_fit", "tidymfrm"))) "facets" else
      if (inherits(x, "mfrm_diagnostics")) "reliability" else
      if (inherits(x, "mfrm_bias")) "bias" else
      if (inherits(x, "mfrm_dff")) "dff" else
      if (inherits(x, "mfrm_gtheory")) "g_study" else
      if (inherits(x, "mfrm_drift")) "drift" else
      if (inherits(x, c("mfrm_comparison", "mfrm_plan_comparison"))) "comparison" else "raters"
  } else {
    component <- match.arg(component)
  }
  engine <- match.arg(engine)
  if (!is.numeric(digits) || length(digits) != 1L || !is.finite(digits) || digits != floor(digits) || digits < 0 || digits > 15)
    stop("digits must be an integer from 0 to 15.", call. = FALSE)
  if (!is.logical(nested) || length(nested) != 1L || is.na(nested) || (nested && !models))
    stop("nested is a logical option for a list of fitted models.", call. = FALSE)
  caption <- NULL
  par_components <- c("raters", "facets", "persons", "steps", "slopes", "population", "explanatory", "interactions")
  if (inherits(x, "tidymfrm") && component == "facets") x <- .tidymfrm_calibration(x)
  if (models) {
    df <- .mfrm_models_table(x, component, match.arg(se_type), level, digits, nested)
  } else if (inherits(x, "mfrm_fit")) {
    caption <- sprintf("%s (%s), %d persons, %d ratings", x$model, x$method, x$n_person, x$n_obs)
    if (component %in% par_components) {
      se_type <- match.arg(se_type)
      df <- .mfrm_labeled_parameter_table(x, component, se_type, level)
    } else if (component == "fit") {
      fm <- .mfrm_resolve_fit_method(x$facets, x$method, "auto")
      caption <- paste0(caption, sprintf(" | Fit statistics (default basis: %s)", fm))
      df <- .mfrm_fit_statistics_table(x)
    } else if (component %in% c("measures", "reliability", "unexpected")) {
      dg <- diagnose_mfrm(x)
      if (component == "unexpected") return(format_mfrm_table(dg, component, engine, digits))
      df <- if (component == "measures") .mfrm_fit_display(dg$measures, dg$fit_method) else dg[[component]]
    } else if (component == "glance") {
      df <- glance(x)
    } else {
      stop("Component '", component, "' is not available on an `mfrm_fit` object.", call. = FALSE)
    }
  } else if (inherits(x, "mfrm_diagnostics")) {
    if (component %in% c("reliability", "fit", "measures"))
      x <- .mfrm_refresh_diagnostic_measures(x)
    rng <- x$mnsq_range %||% c(0.70, 1.30)
    counts <- .mfrm_residual_counts(x)
    basis <- .mfrm_saved_fit_basis(x, required = component %in% c("fit", "measures"))
    caption <- sprintf("Diagnostics: %s (%s) | Active fit basis: %s %s | %s",
                       x$fit$model, x$fit$method, basis %||% "unknown", .mfrm_screen_band(rng),
                       .mfrm_residual_summary(counts$unexpected, counts$evaluated, counts$unavailable))
    df <- switch(component,
      reliability = x$reliability,
      fit = , measures = .mfrm_fit_display(x$measures, basis),
      unexpected = x$unexpected,
      steps = x$steps,
      slopes = .mfrm_slope_display(x$fit),
      stop("Select reliability, measures (or fit), unexpected, steps, or slopes for `mfrm_diagnostics`.", call. = FALSE)
    )
  } else if (inherits(x, "mfrm_bias")) {
    caption <- paste(c(sprintf("Bias analysis (%s)", x$test_label %||% x$method), x$sign_note), collapse = " | ")
    df <- switch(component,
      bias = x$table,
      pairwise = x$pairwise,
      glance = , reliability = x$summary %||% summary(x)$overview,
      stop("Select bias, pairwise, or glance for `mfrm_bias`.", call. = FALSE)
    )
  } else if (inherits(x, "mfrm_dff")) {
    screened <- summary(x)
    cmp_lbl <- if (identical(x$design, "multigroup")) {
      sprintf("%d groups: %s", length(x$groups), paste(x$groups, collapse = ", "))
    } else {
      sprintf("%s vs %s", x$reference, x$focal)
    }
    caption <- paste(c(sprintf("DFF screening (%s | %s: %s)", x$method, x$group, cmp_lbl),
                       x$sign_note, .mfrm_dff_counts(screened$overview)), collapse = " | ")
    df <- switch(component,
      dff = screened$table,
      pairwise = screened$pairwise %||% data.frame(),
      glance = screened$overview,
      stop("Select dff, pairwise, or glance for `mfrm_dff`.", call. = FALSE)
    )
  } else if (inherits(x, "mfrm_fair_average")) {
    x <- .mfrm_refresh_fair_table(x)
    notice <- .mfrm_fair_notice(x)
    caption <- paste(c("Fair Average scores", notice), collapse = " | ")
    df <- x$reference_scores %||% x$stacked
    if (length(notice) && !"InferenceReason" %in% names(df))
      df$InferenceReason <- notice
  } else if (inherits(x, "mfrm_comparison")) {
    s_cmp <- summary(x)
    caption <- s_cmp$comparison_note
    df <- if (component == "comparison") s_cmp$table else if (!is.null(s_cmp$lrt)) s_cmp$lrt else s_cmp$table
  } else if (inherits(x, "mfrm_multivariate_d_study")) {
    df <- summary(x)
  } else if (inherits(x, "mfrm_multivariate_d_comparison")) {
    df <- x$comparisons
  } else if (inherits(x, "mfrm_plan_comparison")) {
    caption <- "Observed-score D-Study and latent-scale precision comparison"
    df <- x$comparison
  } else if (inherits(x, "mfrm_drift")) {
    caption <- .drift_precision_note(x)
    df <- as.data.frame(x, component = if (component == "glance") "summary" else "severity")
  } else if (inherits(x, "tidymfrm")) {
    # Native extractors refresh their input. Other tables need the checked
    # workflow here, including DFF captions built from the reviewed screen.
    delegated <- missing(conf.level) && identical(class(x), "tidymfrm") &&
      .mfrm_standard_summary(x$fit) &&
      if (component == "glance") identical(utils::getS3method("glance", "tidymfrm"), glance.tidymfrm)
      else component %in% c(par_components, "g_study", "d_study", "drift") &&
        identical(utils::getS3method("tidy", "tidymfrm"), tidy.tidymfrm)
    if (!delegated) x <- .tidymfrm_refresh(x)
    if (!missing(conf.level) && !component %in% c(par_components, "g_study"))
      stop("This workflow table does not provide confidence intervals.", call. = FALSE)
    if (component == "glance") {
      df <- glance(x)
    } else if (component == "fit") {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before formatting fit statistics.", call. = FALSE)
      df <- .mfrm_fit_statistics_table(x$fit, x$diagnostics$fit_method %||% "auto")
    } else if (component == "measures") {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before formatting measures.", call. = FALSE)
      dg <- diagnose_mfrm(x$fit, fit_method = x$diagnostics$fit_method %||% "auto")
      df <- .mfrm_fit_display(dg$measures, dg$fit_method)
    } else if (component == "reliability") {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before formatting reliability.", call. = FALSE)
      df <- diagnose_mfrm(x$fit)$reliability
    } else if (component == "unexpected") {
      if (!is.null(x$diagnostics)) {
        df <- x$diagnostics$unexpected
        caption <- .mfrm_residual_note(.tidymfrm_obs_col(x$diagnostics$observations, "UnexpectedFlag"))
      } else {
        if (is.null(x$fit)) stop("Run step_mfrm_measure() before formatting residuals.", call. = FALSE)
        return(format_mfrm_table(diagnose_mfrm(x$fit), component, engine, digits))
      }
    } else if (component %in% c("bias", "pairwise")) {
      if (is.null(x$diagnostics$bias)) stop("No bias results attached; run `step_mfrm_diagnose()`.", call. = FALSE)
      caption <- x$diagnostics$bias$sign_note
      df <- if (component == "pairwise") x$diagnostics$bias$pairwise else x$diagnostics$bias$table
    } else {
      if (component == "dff" && !is.null(x$diagnostics$dff)) {
        dg <- x$diagnostics
        screen <- .tidymfrm_dff_summary(dg)
        caption <- paste(c(sprintf("DFF screening (%s)", x$spec$rater_facet), dg$dff_settings$sign_note,
                           .mfrm_dff_counts(screen$overview)), collapse = " | ")
      }
      df <- tidy(x, component = component, conf.level = level,
                 se_type = if (!missing(se_type)) match.arg(se_type))
      if (component %in% c("raters", "persons", "facets"))
        df <- df[!grepl("^(plugin|post)_(infit|outfit)_", names(df))]
    }
  } else if (is.data.frame(x)) {
    df <- x
  } else {
    if ((level_supplied || alias_supplied) && !component %in% c(par_components, "g_study"))
      stop("This workflow table does not provide confidence intervals.", call. = FALSE)
    df <- tidy(x, component = component, conf.level = level,
               se_type = if (!missing(se_type)) match.arg(se_type))
  }
  df <- .tidymfrm_round_df(df, digits = digits)
  if (identical(engine, "data.frame")) {
    if (!is.null(caption)) attr(df, "caption") <- caption
    return(df)
  }
  if (identical(engine, "markdown")) {
    table <- .tidymfrm_escape_markdown_html(.tidymfrm_fmt_df_md(df, digits = digits))
    return(if (is.null(caption)) table else paste(caption, table, sep = "\n\n"))
  }
  if (identical(engine, "kableExtra")) {
    if (!requireNamespace("knitr", quietly = TRUE) || !requireNamespace("kableExtra", quietly = TRUE)) {
      stop("Install suggested packages 'knitr' and 'kableExtra' to use `engine = 'kableExtra'`.", call. = FALSE)
    }
    kb <- knitr::kable(df, format = "html", digits = digits, caption = caption)
    return(kableExtra::kable_styling(kb, full_width = FALSE))
  }
  if (!requireNamespace("flextable", quietly = TRUE)) {
    stop("Install suggested package 'flextable' to use `engine = 'flextable'`.", call. = FALSE)
  }
  ft <- flextable::flextable(df)
  if (!is.null(caption)) ft <- flextable::set_caption(ft, caption = caption)
  flextable::autofit(flextable::theme_booktabs(ft))
}

.tidymfrm_plan_overview <- function(gt, digits) {
  if (is.null(gt)) return(list(notes = paste(
    "No G-Study result is attached. Check whether the assignments identify the",
    "requested variance components before comparing D-Study plans."
  ), table = NULL))

  ds <- .mfrm_gstudy_plans(gt)
  facets <- .mfrm_plan_facets(gt)
  budgets <- numeric()
  notes <- c("Use G for relative standing under common conditions and Phi for decisions against a fixed standard.",
             .mfrm_plan_comparison_note, .mfrm_observed_status(gt), .mfrm_d_target_note(gt))
  if (!NROW(ds)) return(list(notes = c(notes, "No candidate plans. Supply a D-study grid."), table = NULL))
  if (!is.null(gt[["d_interval"]]))
    notes <- c(notes, sprintf("%g%% %s intervals use the pilot data. A plan chosen by its point estimate can remain uncertain.",
      100 * gt$d_level, if (gt$d_interval == "mls") "individual MLS" else "simultaneous mean-square"),
      "Supported means the lower bound reaches the target. Below means the upper bound misses it. Uncertain spans the target. Unavailable means no usable interval.")
  if (gt$method_code %in% c("anova", "minque0"))
    notes <- c(notes, sprintf("Plan recommendations use the first composite (%s). The table lists all scores and composites.",
                              ds$Score[1L]))
  if (length(gt$nesting)) {
    nested_counts <- paste(names(gt$nesting), "per", gt$nesting)
    notes <- c(notes, paste0("Read nested counts as ", paste(nested_counts, collapse = ", "), "."))
  }
  for (metric in c("Phi", "G")) {
    target <- format(gt$targets[[metric]], trim = TRUE, digits = 15, nsmall = 2)
    n_available <- sum(!is.na(ds[[paste0("MeetsTarget", metric)]]))
    chosen <- gt[[paste0("recommended_for_", tolower(metric))]]
    if (!n_available) {
      why <- paste(unique(ds[[paste0(metric, "Status")]]), collapse = ", ")
      note <- sprintf("All %d candidate plans have unavailable %s (%s). Attainment of the %s target cannot be assessed.",
                      nrow(ds), metric, why, target)
    } else if (!nrow(chosen)) {
      note <- sprintf("None of the %d evaluable plans reaches %s = %s (%d plans unavailable).",
                      n_available, metric, target, nrow(ds) - n_available)
    } else {
      allocation <- paste(paste(facets, unlist(chosen[1L, facets], use.names = FALSE)), collapse = " x ")
      budgets <- c(budgets, chosen$TotalRatingsPerPerson[1L])
      note <- sprintf(paste("For the %s target of %s, the lowest rating count among",
        "evaluable plans that reach the target is %.0f per person (%s, projected %s = %.*f)."),
        metric, target, chosen$TotalRatingsPerPerson[1L], allocation, metric, digits, chosen[[metric]][1L])
    }
    if (nrow(chosen) && !is.null(gt[["d_interval"]])) {
      decision <- chosen[[paste0(metric, "Decision")]][1L]
      reason <- if (decision == "Unavailable") paste0(" (", chosen[[paste0(metric, "IntervalStatus")]][1L], ")") else ""
      note <- paste0(note, " Interval evidence for ", metric, " = ", decision, reason, ".")
    }
    if (.mfrm_reference_only(gt)) note <- gsub("target", "reference", note, fixed = TRUE)
    notes <- c(notes, note)
  }
  equal_count <- ds[ds$TotalRatingsPerPerson %in% budgets,
    c(facets, "TotalRatingsPerPerson", "G", "Phi", "MeetsTargetG", "MeetsTargetPhi",
      if (!is.null(gt[["d_interval"]])) c("GDecision", "PhiDecision")), drop = FALSE]
  equal_count <- equal_count[order(equal_count$TotalRatingsPerPerson), , drop = FALSE]
  if (length(budgets)) notes <- c(notes, paste("These are point projections for the evaluated",
    "designs. Check staffing costs and the availability of comparable raters or criteria."))
  list(notes = notes, table = equal_count)
}

.mfrm_base64_encode <- function(raw_vec) {
  b64 <- strsplit("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", "", fixed = TRUE)[[1L]]
  n <- length(raw_vec)
  if (!n) return("")
  pad <- (3L - (n %% 3L)) %% 3L
  if (pad > 0L) raw_vec <- c(raw_vec, raw(pad))
  x <- as.integer(raw_vec)
  m <- matrix(x, nrow = 3L)
  i1 <- bitwShiftR(m[1L, ], 2L) + 1L
  i2 <- bitwOr(bitwShiftL(bitwAnd(m[1L, ], 3L), 4L), bitwShiftR(m[2L, ], 4L)) + 1L
  i3 <- bitwOr(bitwShiftL(bitwAnd(m[2L, ], 15L), 2L), bitwShiftR(m[3L, ], 6L)) + 1L
  i4 <- bitwAnd(m[3L, ], 63L) + 1L
  idx <- as.vector(rbind(i1, i2, i3, i4))
  chars <- b64[idx]
  if (pad > 0L) chars[seq.int(length(chars) - pad + 1L, length(chars))] <- "="
  paste(chars, collapse = "")
}

.mfrm_anchor_constraints_table <- function(fit) {
  if (is.null(fit) || !inherits(fit, "mfrm_fit")) return(NULL)
  enc <- fit$encoding
  rows <- list()
  if (!is.null(enc$anchor_fixed) && !is.null(enc$anchor_val)) {
    bf <- as.character(enc$base_facets %||% character(0))
    for (f in seq_len(min(length(bf), length(enc$anchor_fixed)))) {
      fx <- which(enc$anchor_fixed[[f]] == 1L)
      if (length(fx)) {
        lv <- enc$facet_levels[[f]][fx]
        rows[[length(rows) + 1L]] <- data.frame(
          Facet = rep(bf[f], length(fx)),
          Level = as.character(lv),
          Constraint = rep("Fixed element", length(fx)),
          Value = as.numeric(enc$anchor_val[[f]][fx]),
          stringsAsFactors = FALSE
        )
      }
    }
  }
  if (!is.null(enc$group_anchors) && NROW(enc$group_anchors) > 0L) {
    ga <- as.data.frame(enc$group_anchors, stringsAsFactors = FALSE)
    rows[[length(rows) + 1L]] <- data.frame(
      Facet = as.character(ga$Facet),
      Level = as.character(ga$Level),
      Constraint = paste0("Group: ", as.character(ga$Group)),
      Value = as.numeric(ga$GroupValue),
      stringsAsFactors = FALSE
    )
  }
  if (!is.null(enc$person_anchor) && any(is.finite(enc$person_anchor))) {
    px <- which(is.finite(enc$person_anchor))
    plv <- if (!is.null(enc$person_levels) && length(enc$person_levels) >= max(px)) {
      as.character(enc$person_levels[px])
    } else {
      as.character(px)
    }
    rows[[length(rows) + 1L]] <- data.frame(
      Facet = rep("Person", length(px)),
      Level = plv,
      Constraint = rep("Fixed person", length(px)),
      Value = as.numeric(enc$person_anchor[px]),
      stringsAsFactors = FALSE
    )
  }
  if (!length(rows)) return(NULL)
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

.mfrm_apa_rename_cols <- function(digits, df, rename_estimate = TRUE) {
  if (!is.data.frame(df) || !ncol(df)) return(df)
  # Identify tests before the APA headings replace their source names.
  df <- .mfrm_report_probabilities(df, digits)
  map <- c(
    ObsCount = "n",
    RatingRows = "Ratings",
    WeightSum = "Weight Sum",
    ObsAvg = "M",
    FairM = "Fair(M)",
    if (isTRUE(rename_estimate)) c(Estimate = "Logit"),
    ModelSE = "SE",
    RealSE = "Real SE",
    SandwichSE = "Sandwich SE",
    InfitMnSq = "Infit",
    OutfitMnSq = "Outfit",
    InfitZSTD = "Infit ZSTD",
    OutfitZSTD = "Outfit ZSTD",
    PostInfitMnSq = "Post. Infit",
    PostOutfitMnSq = "Post. Outfit",
    PostInfitZSTD = "Post. Infit ZSTD",
    PostOutfitZSTD = "Post. Outfit ZSTD",
    DiagnosticFlag = "Screen",
    pValue = "p",
    pAdj = "p_adj",
    pAdjGlobal = "p_adj (Global)",
    SandwichP = "p (Sandwich)",
    SandwichPAdj = "p_adj (Sandwich)",
    SandwichStat = "Wald (Sandwich)",
    SandwichF = "F (Sandwich)",
    SandwichDf1 = "df1 (Sandwich)",
    SandwichDf2 = "df2 (Sandwich)",
    SandwichDf = "df (Sandwich)",
    ScaleLevel = "Scale",
    FromCategory = "From",
    ToCategory = "To",
    ReferenceGroup = "Reference",
    FocalGroup = "Focal",
    GroupsTested = "Groups",
    ObsTotal = "Total n"
  )
  nms <- names(df)
  for (i in seq_along(nms)) {
    nm <- nms[i]
    if (nm %in% names(map)) {
      cand <- unname(map[nm])
      if (!cand %in% nms) nms[i] <- cand
    }
  }
  names(df) <- nms
  df
}

.mfrm_apa_is_logit_detail <- function(heading) {
  (heading %in% c(
    "Anchor constraints",
    "Anchor displacement",
    "Linked benchmark comparison",
    "Dynamic Markov Rater Drift Summary"
  )) || grepl("^Main facet contrasts", heading)
}

.mfrm_apa_is_core_detail <- function(heading) {
  core_exact <- c(
    "GMFRM Discrimination Parameters",
    "Anchor constraints",
    "Anchor displacement",
    "Linked benchmark comparison",
    "Separation, strata, and fixed-effect homogeneity",
    "Differential Facet Functioning (DFF) Group Screening",
    "DFF Pairwise Follow-Up Contrasts",
    "DFF purification and anchors",
    "Dynamic Markov Rater Drift Summary",
    "Common-plan Fair Average"
  )
  (heading %in% core_exact) || grepl("^Main facet contrasts", heading)
}

.mfrm_dff_purification_table <- function(dg) {
  if (is.null(dg) || is.null(dg$dff)) return(NULL)
  st <- dg$dff_settings %||% list()
  pur <- st$purification
  anc <- st$anchor_levels
  has_sw <- is.data.frame(dg$dff) && any(c("SandwichStat", "SandwichP") %in% names(dg$dff))
  if (is.null(pur) && is.null(anc) && !has_sw) return(NULL)
  mode_lbl <- if (isFALSE(pur$enabled) && length(pur$reason)) {
    paste("Purification withheld:", pur$reason)
  } else if (isTRUE(pur$enabled)) {
    "Stepwise purification"
  } else if (length(anc)) {
    "Designated anchors (free baseline)"
  } else {
    "All-other-invariant baseline"
  }
  data.frame(
    Mode = mode_lbl,
    Criterion = if (!is.null(pur) && !is.null(pur$criterion)) as.character(pur$criterion) else "",
    Iterations = if (!is.null(pur) && is.finite(pur$iterations)) as.integer(pur$iterations) else NA_integer_,
    Converged = if (!is.null(pur) && !is.null(pur$converged)) isTRUE(pur$converged) else NA,
    SplitElements = if (!is.null(pur) && length(pur$split_elements)) paste(pur$split_elements, collapse = ", ") else "",
    AnchorElements = if (length(anc)) {
      paste(anc, collapse = ", ")
    } else if (!is.null(pur) && length(pur$anchor_elements)) {
      paste(pur$anchor_elements, collapse = ", ")
    } else {
      ""
    },
    SandwichOmnibus = has_sw,
    stringsAsFactors = FALSE
  )
}

.tidymfrm_as_dff <- function(x) {
  dg <- x$diagnostics
  if (is.null(dg) || is.null(dg$dff)) {
    stop("Run `step_mfrm_diagnose(dff_group = ...)` before plotting DFF results.", call. = FALSE)
  }
  st <- dg$dff_settings %||% list()
  if (is.na(st[["method"]] %||% NA_character_)) {
    stop("Rerun DFF screening to verify the method and contrast units before plotting.", call. = FALSE)
  }
  sign <- st[["facet_sign"]]
  if (is.null(sign) && identical(st$method, "mh")) {
    enc <- x$fit$encoding
    sign <- enc$facet_signs[match(st$facet %||% x$spec$rater_facet, enc$base_facets)]
    if (length(sign) != 1L || !sign %in% c(-1, 1))
      stop("Rerun DFF screening to establish the direction of the matched rating difference.", call. = FALSE)
  }
  dff_obj <- list(
    method = st$method,
    facet = st$facet %||% x$spec$rater_facet %||% "",
    group = st[["group"]],
    design = st$design %||% "pairwise",
    groups = st$groups,
    reference = st$reference,
    focal = st$focal,
    p_adjust = st$p_adjust,
    sign_note = st$sign_note,
    facet_sign = sign,
    repeated = st$repeated,
    logistic_audit = st$logistic_audit,
    mh_matching = st$mh_matching,
    mh_persons = st$mh_persons,
    strata_counts = st$strata_counts,
    table = dg$dff,
    pairwise = dg$dff_pairwise,
    eligibility = dg$dff_eligibility,
    support = dg$dff_support,
    purification = st$purification,
    anchor_levels = st$anchor_levels
  )
  if (isTRUE(dg$split_dff_audited) && dff_obj$method %in% c("mml_lrt", "cml_lrt")) {
    dff_obj$base_readiness <- if (!is.null(x$fit)) .mfrm_readiness(x$fit) else NULL
    dff_obj$quadrature_orders <- if (identical(dff_obj$method, "mml_lrt")) {
      q <- x$fit$quadrature_check$orders
      if (length(q) == 2L && q[2L] > q[1L]) q else {
        q0 <- x$fit$control$quad_points %||% 21L
        c(q0, 2L * q0 + 1L)
      }
    } else NULL
  }
  class(dff_obj) <- "mfrm_dff"
  dff_obj
}

.mfrm_report_figures <- function(x, style = "apa", gaps = NULL) {
  pal <- if (identical(style, "apa")) "viridis" else "okabe_ito"
  specs <- list(
    list(type = "wright", title = "Wright Map of Person Measures, Facet Locations, and Category Thresholds",
         alt = "Wright map displaying distribution of person measures, facet locations, and step thresholds on a common logit scale.",
         cond = !is.null(x$fit)),
    list(type = "raters", title = "Rater Location and Fit Screening Pathway",
         alt = "Rater location estimates plotted against fit mean-square statistics with screening bounds.",
         cond = !is.null(x$diagnostics)),
    list(type = "category_use", title = "Observed and Unused Grades by Rater",
         alt = "Counts for each rater and grade, with unused and unavailable grades distinguished.",
         cond = !is.null(x$fit) && length(.mfrm_rating_values(x$fit)) <= 18L &&
           length(x$fit$encoding$facet_levels[[x$spec$rater_facet]]) <= 24L),
    list(type = "dff_review", title = "Differential Facet Functioning (DFF) Screening Summary",
         alt = "Summary panel of differential facet functioning decisions, counts, and test statistics.",
         cond = !is.null(x$diagnostics$dff)),
    list(type = "drift", title = "Dynamic Markov Rater Severity Drift Trajectories",
         alt = "Wave-by-wave rater severity drift trajectories across rating occasions.",
         cond = !is.null(x[["drift"]])),
    list(type = "cut_sensitivity", title = "Cut-Score Pass Rate and Borderline Examinee Sensitivity",
         alt = "Pass rates and borderline examinee counts across candidate Fair(M) cutoffs.",
         cond = NROW(x$diagnostics$decisions) > 0L)
  )
  figs <- list()
  save_fig <- function(p, title, alt, note_override = NULL) {
    if (!inherits(p, "ggplot")) return(invisible(NULL))
    tf <- tempfile(fileext = ".png")
    ok <- tryCatch({
      ggplot2::ggsave(filename = tf, plot = p, width = 7.2, height = 4.5, dpi = 150, bg = "white")
      file.exists(tf)
    }, error = function(e) FALSE)
    if (!isTRUE(ok)) {
      if (file.exists(tf)) unlink(tf)
      return(invisible(NULL))
    }
    nt <- if (!is.null(note_override)) note_override else attr(p, "mfrm_notes", exact = TRUE)
    figs[[length(figs) + 1L]] <<- list(
      title = title,
      alt = alt,
      note = if (length(nt)) paste(nt, collapse = " ") else "",
      path = tf
    )
  }
  if (!is.null(gaps)) {
    # Reuse the unrounded report rows, including withheld targets and the original family.
    panels <- .mfrm_group_forest(gaps, "viridis", 11, per_page = 6L, ask = FALSE)
    if (!inherits(panels, "mfrm_plot_pages")) panels <- list(panels)
    for (panel in panels) {
      save_fig(panel, "Latent Group Contrasts for the Observed Rater Panel",
               "Focal minus reference mean ability in logits. Withheld comparisons have a reason and no point.")
    }
  }
  # The assessment report has already refreshed this workflow. Keep custom
  # plot methods on the public dispatch path.
  draw_panel <- if (identical(class(x), "tidymfrm") && .mfrm_standard_summary(x$fit) &&
                    identical(utils::getS3method("plot", "tidymfrm"), plot.tidymfrm))
    .mfrm_workflow_plot else plot
  for (sp in specs) {
    if (!isTRUE(sp$cond)) next
    p <- tryCatch(draw_panel(x, type = sp$type, palette = pal, draw = FALSE), error = function(e) NULL)
    save_fig(p, sp$title, sp$alt)
  }
  dg <- x$diagnostics
  st <- dg$dff_settings %||% list()
  if (identical(st$design, "multigroup") && NROW(dg$dff_pairwise) > 0L) {
    p_mg <- tryCatch(plot(.tidymfrm_as_dff(x), type = "pairwise", palette = pal), error = function(e) NULL)
    save_fig(
      p_mg,
      "Multi-Group DFF Pairwise Contrast Forest Plot",
      "Forest plot of multi-group DFF pairwise contrasts with unadjusted 95% confidence intervals."
    )
  }
  figs
}

.mfrm_report_manifest <- function(manifest, refit = NULL) {
  runtime <- .mfrm_runtime()
  if (length(refit))
    names(refit) <- paste0("group_refit_", sub("^calibration_", "", names(refit)))
  .mfrm_manifest_table(c(manifest, refit, report_mfrmr = runtime[["mfrmr"]], report_R = runtime[["R"]]))
}

.mfrm_methods_specification_text <- function(fit, n_input_rows = NULL, wf = NULL,
                                               readiness = .mfrm_readiness(fit)) {
  if (is.null(fit) || !inherits(fit, "mfrm_fit")) return(NULL)
  enc <- fit$encoding
  ctrl <- fit$control %||% list()
  ver <- .mfrm_calibration_version(fit)

  model_full <- switch(
    as.character(fit$model %||% ""),
    RSM = "Rating Scale Model (RSM)",
    PCM = "Partial Credit Model (PCM)",
    GPCM = "Generalized Many-Facet Rasch / Partial Credit Model (GPCM)",
    as.character(fit$model)
  )
  fixed_people <- .mfrm_all_fixed_people(fit)
  method_full <- switch(
    as.character(fit$method %||% ""),
    MML = if (fixed_people) "maximum likelihood with all person measures fixed (MML engine)"
      else "marginal maximum likelihood (MML)",
    CML = "conditional maximum likelihood (CML)",
    JML = "joint maximum likelihood (JML)",
    JML_jeffreys = "Jeffreys-penalized joint maximum likelihood (JML_jeffreys)",
    as.character(fit$method)
  )

  # 1. Model, estimator, software, sample, and rubric scale
  omit_txt <- ""
  if (!is.null(n_input_rows) && is.finite(n_input_rows) && n_input_rows > fit$n_obs) {
    omit_txt <- sprintf(" (%d input row(s) omitted)", as.integer(n_input_rows - fit$n_obs))
  }
  n_cats <- if (is.finite(fit$rating_min) && is.finite(fit$rating_max)) {
    as.integer(fit$rating_max - fit$rating_min + 1L)
  } else {
    NA_integer_
  }
  scale_txt <- if (!is.null(fit$rating_levels)) {
    sprintf(" on a declared %d-category scale (ordered grades %s)",
            n_cats, paste(fit$rating_levels, collapse = ", "))
  } else if (is.finite(n_cats)) {
    rsrc <- .mfrm_rating_range_source(fit)
    if (identical(rsrc, "declared")) {
      sprintf(" on a declared %d-category scale (%.0f to %.0f)", n_cats, fit$rating_min, fit$rating_max)
    } else if (identical(rsrc, "observed")) {
      sprintf(" on an observed %d-category scale (%.0f to %.0f; bounds inferred from data)",
              n_cats, fit$rating_min, fit$rating_max)
    } else {
      sprintf(" on a partially declared %d-category scale (%.0f to %.0f)",
              n_cats, fit$rating_min, fit$rating_max)
    }
  } else {
    ""
  }
  mod_bits <- character(0)
  if (!is.null(enc$weight_col) && nzchar(as.character(enc$weight_col[1L]))) {
    mod_bits <- c(mod_bits, sprintf("using observation weights from column '%s'", as.character(enc$weight_col[1L])))
  }
  if ("MLEEstimate" %in% names(fit$facets) || "ShrunkEstimate" %in% names(fit$facets)) {
    mod_bits <- c(mod_bits, "with post-hoc empirical Bayes shrinkage applied to facet locations")
  }
  f_pen <- ctrl$facet_l2_pen %||% NA_real_
  i_pen <- ctrl$interaction_l2_pen %||% NA_real_
  pen_bits <- c(
    if (is.finite(f_pen) && f_pen > 0) sprintf("facet L2 = %.3g", as.numeric(f_pen)),
    if (is.finite(i_pen) && i_pen > 0) sprintf("interaction L2 = %.3g", as.numeric(i_pen))
  )
  if (length(pen_bits)) {
    mod_bits <- c(mod_bits, sprintf("with ridge penalties (%s)", paste(pen_bits, collapse = ", ")))
  }
  mod_txt <- if (length(mod_bits)) paste0(" ", paste(mod_bits, collapse = "; ")) else ""
  s1 <- sprintf(
    "A %s was fitted using %s in mfrmr (version %s) to %d retained ratings from %d examinees%s%s%s.",
    model_full, method_full, ver, as.integer(fit$n_obs), as.integer(fit$n_person), omit_txt, scale_txt, mod_txt
  )

  # 2. Facet polarity (sign orientation)
  base_facets <- as.character(enc$base_facets %||% character(0))
  n_bf <- length(base_facets)
  fdummy <- if (!is.null(enc$facet_dummy)) as.integer(enc$facet_dummy[seq_len(n_bf)]) else integer(n_bf)
  fnonc <- if (!is.null(enc$facet_noncenter)) as.integer(enc$facet_noncenter[seq_len(n_bf)]) else integer(n_bf)
  active_idx <- which(fdummy == 0L)
  dummy_facets <- base_facets[fdummy == 1L]

  f_signs <- vapply(base_facets, function(fn) {
    rows <- fit$facets[as.character(fit$facets$Facet) == fn, , drop = FALSE]
    if (nrow(rows) && "Sign" %in% names(rows) && any(is.finite(rows$Sign))) {
      as.numeric(rows$Sign[which(is.finite(rows$Sign))[1L]])
    } else {
      -1.0
    }
  }, numeric(1L))
  neg_facets <- base_facets[fdummy == 0L & f_signs < 0]
  pos_facets <- base_facets[fdummy == 0L & f_signs > 0]

  join_names <- function(x) {
    if (length(x) <= 1L) return(x)
    if (length(x) == 2L) return(paste(x, collapse = " and "))
    paste0(paste(x[-length(x)], collapse = ", "), ", and ", x[length(x)])
  }

  pol_parts <- "Higher person measures indicate higher expected ratings, holding other effects constant"
  if (length(neg_facets)) {
    pol_parts <- c(pol_parts, sprintf(
      "%s %s negatively oriented (subtracted in the linear predictor; higher logits predict lower ratings)",
      join_names(neg_facets), if (length(neg_facets) == 1L) "was" else "were"
    ))
  }
  if (length(pos_facets)) {
    pol_parts <- c(pol_parts, sprintf(
      "%s %s positively oriented (added in the linear predictor; higher logits predict higher ratings%s)",
      join_names(pos_facets), if (length(pos_facets) == 1L) "was" else "were",
      if (is.null(fit[["direction"]])) ", conventionally called greater leniency or easiness when high scores are preferred" else ""
    ))
  }
  if (length(dummy_facets)) {
    pol_parts <- c(pol_parts, sprintf(
      "dummy facet(s) %s had main-effect locations fixed at 0 logits",
      paste(dummy_facets, collapse = ", ")
    ))
  }
  s2 <- paste(c(.mfrm_direction_note(fit), paste0(paste(pol_parts, collapse = ". "), ".")), collapse = " ")

  # 3. Origin, centering, person population, and anchors
  centered_facets <- base_facets[active_idx[fnonc[active_idx] == 0L]]
  uncentered_facets <- base_facets[active_idx[fnonc[active_idx] == 1L]]
  n_facet_anc <- if (!is.null(enc$anchor_fixed)) {
    sum(vapply(enc$anchor_fixed, function(a) sum(a == 1L), integer(1L)))
  } else {
    0L
  }
  n_grp_anc <- if (NROW(enc$group_anchors)) {
    nrow(unique(enc$group_anchors[c("Facet", "Group")]))
  } else 0L
  n_pers_anc <- if (!is.null(enc$person_anchor)) sum(is.finite(enc$person_anchor)) else 0L

  cscope <- enc$centering_scope %||% 0L
  origin_parts <- character(0)
  if (length(centered_facets)) {
    has_any_anc <- FALSE
    if (!is.null(enc$anchor_fixed)) {
      for (fn in centered_facets) {
        idx_f <- match(fn, base_facets)
        if (!is.na(idx_f) && idx_f <= length(enc$anchor_fixed) && any(enc$anchor_fixed[[idx_f]] == 1L)) {
          has_any_anc <- TRUE
        }
      }
    }
    scope_txt <- if (identical(as.integer(cscope), 1L) || !has_any_anc) {
      "across all levels"
    } else {
      "across unanchored levels"
    }
    origin_parts <- c(origin_parts, sprintf(
      "locations for %s were centered to sum to zero (mean = 0 logits) %s",
      join_names(centered_facets), scope_txt
    ))
  }
  if (length(uncentered_facets)) {
    origin_parts <- c(origin_parts, sprintf(
      "%s %s left uncentered (free origin)",
      join_names(uncentered_facets), if (length(uncentered_facets) == 1L) "was" else "were"
    ))
  }

  pop <- fit$population %||% list()
  if (fixed_people) {
    origin_parts <- c(origin_parts, "all person measures were fixed at their supplied values. No person distribution was fitted or integrated")
  } else if (identical(fit$method, "MML")) {
    pmode <- as.character(pop$mode %||% "unknown")
    psig <- as.numeric(pop$sigma %||% NA_real_)
    pcoef <- pop$coefficients
    ptab <- pop$table
    sd_estimated <- is.data.frame(ptab) && "SD" %in% as.character(ptab$Term)
    if (identical(pmode, "unknown")) {
      origin_parts <- c(origin_parts, "the population specification was not recorded")
    } else if (identical(pmode, "fixed")) {
      origin_parts <- c(origin_parts, sprintf(
        "the latent person distribution was fixed at N(0, %.3g^2) (mean fixed at 0 logits, SD fixed at %.3g %s)",
        psig, psig, if (isTRUE(all.equal(psig, 1.0))) "logit" else "logits"
      ))
    } else if (!length(pcoef)) {
      origin_parts <- c(origin_parts, sprintf(
        "the latent person distribution was modeled as zero-mean normal N(0, SD^2) with mean fixed at 0 logits and %s SD (%.3f logits)",
        if (sd_estimated) "freely estimated" else "fixed", psig
      ))
    } else if (length(pcoef) == 1L && identical(names(pcoef), "(Intercept)")) {
      origin_parts <- c(origin_parts, sprintf(
        "the latent person distribution was modeled as normal with a freely estimated mean (%.3f logits) and %s SD (%.3f logits)",
        as.numeric(pcoef[1L]), if (sd_estimated) "freely estimated" else "fixed", psig
      ))
    } else {
      cov_nms <- setdiff(names(pcoef), "(Intercept)")
      origin_parts <- c(origin_parts, sprintf(
        "the latent person distribution followed a normal latent regression on %s%s with %s residual SD %.3f logits",
        paste(cov_nms, collapse = ", "), if ("(Intercept)" %in% names(pcoef)) "" else " without an intercept",
        if (sd_estimated) "freely estimated" else "fixed", psig
      ))
    }
  } else if (identical(fit$method, "CML")) {
    origin_parts <- c(origin_parts,
      "person abilities were conditioned out via sufficient total scores during facet calibration (no person distribution assumed)")
  } else {
    xt <- ctrl[["xtreme"]]
    origin_parts <- c(origin_parts, sprintf(
      "person abilities were estimated jointly with facet locations (extreme-score adjustment xtreme = %s)",
      if (is.null(xt)) "unknown" else sprintf("%.3g", xt)
    ))
  }

  if (n_facet_anc > 0L || n_grp_anc > 0L || n_pers_anc > 0L) {
    anc_bits <- c(
      if (n_facet_anc > 0L) sprintf("%d fixed facet element(s)", n_facet_anc),
      if (n_grp_anc > 0L) sprintf("%d group anchor constraint(s)", n_grp_anc),
      if (n_pers_anc > 0L) sprintf("%d fixed person ability benchmark(s)", n_pers_anc)
    )
    origin_parts <- c(origin_parts, paste("the calibration imposed", paste(anc_bits, collapse = ", ")))
  }
  s3 <- paste0("To identify the logit scale origin, ", paste(origin_parts, collapse = "; "), ".")

  # 4. Step structure, interactions, and GPCM scale unit
  struct_parts <- character(0)
  step_lbl <- tryCatch(.mfrm_step_label(enc), error = function(e) NA_character_)
  if (identical(fit$model, "RSM")) {
    struct_parts <- c(struct_parts, "Category thresholds were shared across facets (Andrich rating scale)")
  } else if (!is.na(step_lbl) && nzchar(step_lbl)) {
    if (identical(step_lbl, "Common")) {
      struct_parts <- c(struct_parts, "Category thresholds were shared across facets")
    } else {
      struct_parts <- c(struct_parts, sprintf("Category thresholds varied by %s", step_lbl))
    }
  }
  if (!is.null(enc$interaction_pairs) && length(enc$interaction_pairs) > 0L) {
    pair_nms <- vapply(enc$interaction_pairs, function(p) paste(p, collapse = ":"), character(1L))
    ipol <- enc$interaction_policy %||% "strict"
    struct_parts <- c(struct_parts, sprintf(
      "pairwise interaction(s) (%s) were included%s",
      paste(pair_nms, collapse = ", "),
      if (!identical(ipol, "strict")) sprintf(" under policy '%s'", ipol) else ""
    ))
  }
  if (identical(fit$model, "GPCM")) {
    sl <- .mfrm_slope_display(fit)
    sl_fac <- paste(unique(sl$Facet), collapse = ", ")
    sl_type <- enc$slope_type %||% if (isTRUE(enc$slope_formula == 1L)) "ability_only" else "full_predictor"
    id_desc <- paste(unique(paste(sl$Facet, sl$ScaleConstraint)), collapse = ", ")
    if (identical(fit$method, "MML") && identical(enc$gpcm_mml_identification, "fixed_standard_normal"))
      id_desc <- paste("scale unit identified via a standard-normal N(0, 1) person distribution,", id_desc)
    sl_prior <- ctrl$slope_prior_sd %||% NA_real_
    prior_txt <- if (is.finite(sl_prior)) sprintf("; log-slope normal prior SD = %.3g", as.numeric(sl_prior)) else ""
    struct_parts <- c(struct_parts, sprintf(
      "discrimination slopes were estimated for %s (%s placement, %s%s)",
      sl_fac, sl_type, id_desc, prior_txt
    ))
  }
  s4 <- if (length(struct_parts)) paste0(paste(struct_parts, collapse = "; "), ".") else ""

  # 5. Primary scoring, numerical controls, and readiness
  q_txt <- ""
  if (identical(fit$method, "MML") && !fixed_people) {
    qp <- ctrl$quad_points %||% NA_integer_
    qmode <- if (is.null(ctrl[["adaptive_quad"]])) "unspecified" else
      if (isTRUE(ctrl$adaptive_quad)) "adaptive" else "fixed"
    if (is.finite(qp)) {
      q_txt <- sprintf(" with %d-point %s Gauss-Hermite quadrature", as.integer(qp), qmode)
    }
  }
  rd <- if (is.null(wf) || .mfrm_standard_summary(fit)) readiness else .mfrm_readiness(fit)
  rd_txt <- if (isTRUE(rd$ready)) {
    "ready"
  } else {
    rc <- rd$reason_codes
    if (length(rc)) sprintf("%s (%s)", rd$status, paste(rc, collapse = ", ")) else as.character(rd$status)
  }
  s5 <- sprintf(
    "%s. Optimization %s (inference status: %s).",
    if (fixed_people) "Person scores were supplied benchmarks" else
      sprintf("%s used %s%s", if (n_pers_anc) "Unanchored person measures" else "Primary person measures",
              as.character(fit$score_method %||% "default"), q_txt),
    if (isTRUE(fit$converged)) "converged" else "did not converge",
    rd_txt
  )

  extra_sentences <- character(0)
  if (!is.null(wf)) {
    dg <- wf$diagnostics
    if (!is.null(dg) && !is.null(dg$dff)) {
      st <- dg$dff_settings %||% list()
      is_mg <- identical(st$design, "multigroup")
      grp_cnt <- if (length(st$groups)) length(st$groups) else NA_integer_
      design_txt <- if (is_mg && is.finite(grp_cnt)) {
        sprintf("%d-group omnibus tests with protected pairwise follow-ups", grp_cnt)
      } else {
        sprintf("two-group comparison (%s vs. %s)", st$focal %||% dg$dff[["FocalGroup"]][1L] %||% "focal",
                st$reference %||% dg$dff[["ReferenceGroup"]][1L] %||% "reference")
      }
      pur_txt <- ""
      if (!is.null(st$purification) && isTRUE(st$purification$enabled)) {
        pur_txt <- sprintf("; stepwise purification ran %d iteration(s) (%s)",
                           as.integer(st$purification$iterations %||% 0L),
                           if (isTRUE(st$purification$converged)) "converged" else "did not converge")
      } else if (length(st$anchor_levels)) {
        pur_txt <- sprintf("; free-baseline designated anchor(s): %s", paste(st$anchor_levels, collapse = ", "))
      }
      sw_txt <- if (is.data.frame(dg$dff) && "SandwichP" %in% names(dg$dff)) {
        ", supplemented by person-clustered sandwich omnibus Wald tests"
      } else {
        ""
      }
      # The saved eligibility table records the threshold actually applied.
      # Neither the current defaults nor adjusted p-values identify old settings.
      minimum <- dg[["dff_eligibility"]][["MinObs"]][1L] %||% NA_integer_
      details <- c(design_txt, if (is.finite(minimum)) paste("min_obs =", minimum),
                   if (!is.na(st$p_adjust %||% NA_character_)) paste(st$p_adjust, "adjustment"))
      extra_sentences <- c(extra_sentences, paste0(
        "Differential facet functioning (DFF) for ", st$facet %||% dg$dff[["Facet"]][1L] %||% "the target facet",
        if (!is.na(st[["group"]] %||% NA_character_)) paste(" across", st[["group"]]),
        " was screened",
        if (!is.na(st$method %||% NA_character_)) paste(" using", st$method),
        " (", paste(details, collapse = ", "), sw_txt, pur_txt, ")."
      ), .tidymfrm_dff_migration_note(dg))
    }
    dr <- wf[["drift"]]
    if (!is.null(dr)) {
      d_mode <- dr$settings$drift_mode %||% "markov"
      d_waves <- if (is.data.frame(dr$severity_table)) length(unique(dr$severity_table$Time)) else NA_integer_
      d_curv <- dr$checks$HyperCurvaturePositive
      extra_sentences <- c(extra_sentences, sprintf(
        "Dynamic rater drift was modeled across %s wave(s) using %s in mfrmr (version %s)%s.",
        if (is.finite(d_waves)) as.character(d_waves) else "multiple",
        as.character(d_mode), .mfrm_calibration_version(dr),
        if (!is.null(d_curv)) sprintf(" (hyperparameter curvature positive: %s)", if (isTRUE(d_curv)) "yes" else "no") else ""
      ), .drift_design_note(dr), .drift_precision_note(dr))
    }
    tl <- wf[["testlet"]]
    if (!is.null(tl)) {
      t_cols <- tl$testlet %||% tl$prep$testlet_cols %||% "block"
      t_rd <- tl$readiness$status %||% "unknown"
      extra_sentences <- c(extra_sentences, sprintf(
        "Within-person local dependence was audited with a %d-stage random-testlet %s model in mfrmr (version %s) (%s; readiness: %s).",
        length(t_cols), as.character(tl$model %||% "RSM"), .mfrm_calibration_version(tl),
        paste(t_cols, collapse = ", "), as.character(t_rd)
      ))
    }
  }

  paste(Filter(nzchar, c(s1, s2, s3, s4, .mfrm_slope_note(fit), s5, extra_sentences)), collapse = " ")
}

.mfrm_testlet_methods_spec <- function(object) {
  if (is.null(object) || !inherits(object, "mfrm_testlet")) return(NULL)
  ver <- .mfrm_calibration_version(object)
  t_cols <- paste(object$testlet %||% "block", collapse = " -> ")
  n_cats <- if (is.finite(object$rating_min) && is.finite(object$rating_max)) {
    as.integer(object$rating_max - object$rating_min + 1L)
  } else NA_integer_
  scale_txt <- if (!is.null(object$rating_levels)) {
    sprintf(" on a declared %d-category scale (ordered grades %s)",
            n_cats, paste(object$rating_levels, collapse = ", "))
  } else if (is.finite(n_cats)) {
    sprintf(" on a %d-category scale (%.0f to %.0f)", n_cats, object$rating_min, object$rating_max)
  } else ""
  fc <- object$facets
  pol_txt <- ""
  if (is.data.frame(fc) && nrow(fc) && "Facet" %in% names(fc)) {
    f_nms <- unique(as.character(fc$Facet))
    if ("Sign" %in% names(fc)) {
      s_vals <- vapply(f_nms, function(fn) {
        rr <- fc$Sign[as.character(fc$Facet) == fn]
        if (any(is.finite(rr))) as.numeric(rr[which(is.finite(rr))[1L]]) else -1
      }, numeric(1L))
      neg_f <- f_nms[s_vals < 0]; pos_f <- f_nms[s_vals > 0]
      bits <- c(
        if (length(neg_f)) sprintf("%s negatively oriented", paste(neg_f, collapse = ", ")),
        if (length(pos_f)) sprintf("%s positively oriented", paste(pos_f, collapse = ", "))
      )
      if (length(bits)) pol_txt <- paste0(" Facet polarity: ", paste(bits, collapse = "; "), ".")
    }
  }
  vc <- object$variance_components
  vc_txt <- if (is.data.frame(vc) && nrow(vc) && all(c("Component", "Variance") %in% names(vc))) {
    sprintf(" Random-effect variances: %s.",
            paste(sprintf("%s = %.3f", as.character(vc$Component), as.numeric(vc$Variance)), collapse = ", "))
  } else ""
  q_vals <- stats::na.omit(object$quadrature %||% numeric(0))
  q_txt <- if (length(q_vals)) sprintf(" using (%s)-point Gauss-Hermite quadrature", paste(q_vals, collapse = ", ")) else ""
  rd <- object$readiness %||% list(status = "unknown", reason_codes = character(0))
  rd_txt <- if (isTRUE(rd$ready)) "ready" else {
    rc <- rd$reason_codes
    if (length(rc)) sprintf("%s (%s)", rd$status, paste(rc, collapse = ", ")) else as.character(rd$status)
  }
  step_txt <- if (identical(object$model, "RSM") || is.null(object$step_facet)) {
    "shared category thresholds"
  } else {
    sprintf("category thresholds varying by %s", paste(object$step_facet, collapse = ", "))
  }
  sl_txt <- if (identical(object$model, "GPCM") && length(object$slope_facet)) {
    sprintf("; discrimination slopes for %s (%s)", paste(object$slope_facet, collapse = ", "),
            object$slope_type %||% "full_predictor")
  } else ""
  sprintf(
    "A random-testlet %s model (hierarchy: Person -> %s) was fitted via marginal maximum likelihood in mfrmr (version %s) to %.0f retained ratings from %d examinees%s (%s%s)%s.%s%s Primary person measures used EAP; optimization %s (inference status: %s).",
    as.character(object$model %||% "RSM"), t_cols, ver,
    as.numeric(object$n_obs), as.integer(object$n_person), scale_txt,
    step_txt, sl_txt, q_txt, pol_txt, vc_txt,
    if (isTRUE(object$converged)) "converged" else "did not converge", rd_txt
  )
}

.mfrm_drift_methods_spec <- function(object) {
  if (is.null(object) || !inherits(object, "mfrm_drift")) return(NULL)
  ver <- .mfrm_calibration_version(object)
  ms <- object$model_summary
  st <- object$settings %||% list()
  ck <- object$checks %||% list()
  id_txt <- if (isTRUE(ck$Wave1Centered)) {
    "Wave-1 rater severities were sum-to-zero centered to identify the origin with a freely estimated cohort ability mean"
  } else if (!isTRUE(st$est_pop_mean) && !is.null(st$person_mean)) {
    sprintf("Cohort ability mean was fixed at %.3f logits", as.numeric(st$person_mean))
  } else {
    "Origin constraints followed the fitted rater-wave specification"
  }
  n_anc <- NROW(object$input$anchors)
  anc_txt <- if (n_anc > 0L) sprintf("; %d fixed anchor(s) applied", n_anc) else ""
  bridge_txt <- if (isTRUE(ck$StationaryCohortRequired)) {
    "; cross-wave shifts relied on a stationary cohort distribution"
  } else ""
  rd_txt <- if (isTRUE(ck$NumericalReady) && isTRUE(ck$InformationPositive) && !isTRUE(ck$PopSDAtBoundary) &&
                !length(.drift_design_note(object)) &&
                (!st$drift_mode %in% c("markov_hetero", "markov_homo") || isTRUE(ck$HyperCurvaturePositive))) {
    "ready"
  } else {
    "review_required"
  }
  method <- sprintf(
    "A dynamic Markov rater-severity drift %s model (%s) was fitted via marginal maximum likelihood in mfrmr (version %s) to %d retained ratings from %d examinees, %d raters, and %d wave(s) on a %d-category scale (%d-point quadrature). %s%s%s. Hyperparameter curvature positive: %s (inference status: %s).",
    as.character(ms$Model %||% st$model %||% "RSM"),
    as.character(ms$DriftMode %||% st$drift_mode %||% "markov"),
    ver, as.integer(ms$NObs), as.integer(ms$NPersons), as.integer(ms$NRaters),
    as.integer(ms$NWaves), as.integer(ms$NCategories), as.integer(st$quad_points %||% NA_integer_),
    id_txt, anc_txt, bridge_txt,
    if (isTRUE(ck$HyperCurvaturePositive)) "yes" else "no", rd_txt
  )
  paste(c(method, .drift_design_note(object), .drift_precision_note(object)), collapse = " ")
}

#' Create an assessment report, a rater card or a scoring report
#'
#' Supply a workflow to summarize the assessment or name one `rater`
#' to prepare individual feedback. Supply a scoring batch to review new
#' scores under fixed calibration. Start with the opening summary.
#' Check who was included, which decisions are pending and why.
#' The default returns Markdown for review before sharing.
#' @param x A workflow from [mfrm_analysis()] or [mfrm_workflow()], or a
#'   fixed-calibration scoring batch from [score_mfrm_bundle()].
#' @param format Choose `"markdown"` (default), standalone `"html"` or
#'   `"docx"` (requires **officer**).
#' @param file Optional output path. Required for `format = "docx"`.
#' @param title Report heading string.
#' @param include_rater_cards If `TRUE` (default), append individual
#'   feedback cards for each rater. Omitting the cards
#'   and setting `max_unexpected = 0` still leaves identifiers in rater tables,
#'   linkage notes and supporting observations for contrasts. Review the report
#'   before sharing it.
#' @param max_unexpected Maximum number of unexpected rating rows (`|StdResidual| >= 2`)
#'   to list (default `10L`).
#' @param digits Decimal places in formatted tables (default `3L`). Test
#'   probabilities use at least three places. Values below 0.001
#'   are shown as less than .001.
#' @param rater Optional ID for a detailed feedback card. With
#'   `readiness_scope = "partial"` in [step_mfrm_diagnose()], check
#'   the locally eligible rater's component. A local screen cannot
#'   establish a common severity scale or rank across the whole panel.
#' @param tolerance Optional practical tolerance in logits. Supply a nonnegative half-width or a lower and upper limit containing zero.
#' @param facet_contrasts Optional named list of signed contrasts for the assessment report.
#' @param group_contrasts Optional named list of arguments to [mfrm_group_contrasts()]
#'   for the assessment report. Supply `group`, `covariate`, `at` and `reference`.
#'   The workflow supplies the fit and default rater facet. Include `primary` to
#'   identify a planned comparison and `adjust = "bonferroni"` for simultaneous
#'   intervals across the requested family. Intervals are pointwise by default.
#'   Set `level` and `contrast_se_type` on this report.
#' @param population_alternative Optional second MML fit for a population sensitivity
#'   comparison of `facet_contrasts`. See [mfrm_contrasts()].
#' @param contrast_facet Facet for these contrasts. Defaults to the workflow rater facet.
#' @param response_id Optional performance identifier for direct overlap in [mfrm_contrasts()].
#' @param criterion_facet Optional non-rater facet for within-criterion score
#'   SDs, residual versus expected-score correlations and matched residual
#'   associations. These descriptive correlations alone cannot diagnose
#'   central tendency or halo. Their null baseline depends on the model
#'   and assignment. Neither zero nor a fixed negative correction is a
#'   calibrated cutoff.
#' @param reference_plan Optional common rating plan for person Fair Average
#'   intervals in rubric units. See [fair_average_table()].
#' @param fair_level Level of the conditional normal approximation for common-plan scores.
#' @param se_type Optional calibration interval tables using model, real or sandwich SE.
#'   Real SE covers facets. Model and MML sandwich SE also cover steps and slopes.
#'   A focused report shows the requested rater's location interval.
#' @param contrast_se_type Optional covariance basis (`"model"` or `"sandwich"`) for
#'   `facet_contrasts` and `group_contrasts`. Defaults to `"sandwich"` when `se_type = "sandwich"`, and
#'   `"model"` otherwise (including when `se_type = "real"` is selected for individual elements).
#' @param level Confidence level for parameter intervals (default `0.95`).
#'   Supplying a level alone selects model SE. Omit both arguments for the usual report.
#' @param conf.level Deprecated alias for `level`.
#' @param style Use `"apa"` (default) for APA-style headings, an executive
#'   summary, numbered core and supplementary tables, notes, HTML rules,
#'   split wide Word tables and reporting references. Use `"default"`
#'   for the legacy layout. Applies to reports and individual cards.
#' @param include_plots Set to `TRUE` for workflow figures, including the
#'   Wright map and available diagnostic, DFF, drift and cutoff panels.
#'   With `group_contrasts`, figures use unrounded results with up to six
#'   comparisons per page, including withheld comparisons. Markdown saves
#'   figures beside `file` or embeds them when `file = NULL`. HTML and
#'   Word embed figures. The default is `FALSE`.
#' @return Character string containing the formatted Markdown/HTML report, or
#'   the output `.docx` file path (invisibly when `file` is supplied).
#' @details
#' \subsection{Reading an assessment report}{
#' Check the calibration status before interpreting uncertainty. During
#' calibration review the main facet, step and rater tables omit standard
#' errors and feedback cards omit adjusted scores. A standalone card keeps
#' the descriptive location if weights alone prompted review. Follow
#' [mfrmr_messages] to investigate a hold.
#'
#' For a planned roster, distinguish assigned cells with no input rows
#' from those with only unusable ratings. The denominator is the number
#' of planned cells for that level. Each facet summarizes the same
#' assignments. Compare equal-count plans in the D-study section.
#'
#' `RatingRows` counts retained positive-weight ratings. `WeightSum` adds
#' their weights. Observed means weight those scores, including extremes.
#' `DiagnosticWeight` and `DiagnosticObsAvg` describe the rows used for fit.
#' Fair(M) gives a model expectation in rubric units under reference
#' conditions. Under the default sign a higher rater location predicts
#' lower ratings. With `direction`, the report and the individual rater
#' card show the endpoint meanings and the decision rule. Check the
#' category use table before interpreting the observed range. The report
#' includes the count grid with plots for up to 24 raters and 18 grades.
#' }
#' \subsection{Using rater feedback}{
#' A focused card describes severity rank in a connected panel, rubric
#' scores, fit, dispersion and the largest unexpected ratings. Rater SDs
#' use unweighted scores. Endpoint counts use each rating's applicable
#' limits. Between-criterion residual correlations need matched performance
#' contexts and are withheld when the observed scores do not vary.
#'
#' `InputRow` indexes the supplied data, starting at one. Only finite
#' standardized residuals contribute to the unexpected count. During review,
#' these residuals describe the provisional fit. Check the original
#' records. A large residual alone cannot establish an error, and passing
#' a screen cannot establish suitability.
#'
#' Only tested pairwise contrasts enter the ranking. A separate table
#' counts withheld comparisons by reason. Use `summary(wf)$pairwise_bias`
#' for all rows. The differential facet functioning (DFF) screen examines
#' rater severity across groups. Read group counts, exclusions and next
#' checks in the full report or the selected rater's card.
#' }
#' \subsection{Comparing latent group means}{
#' Use `group_contrasts` to study differences in mean ability. Check the
#' subtraction order, target, adjustment and calibration assumptions.
#' An unavailable comparison has no estimated direction. Preserve the
#' exact request and unrounded results. For a workflow, call
#' `summary(wf, group_contrasts = request, se_type = "sandwich")` and
#' keep `report_tables[["Latent group contrasts"]]`. The corresponding
#' direct fit summary stores `$group_contrasts`.
#' }
#' \subsection{Reporting methods and limitations}{
#' `summary(wf)$methods_specification` and `summary(fit)$methods_specification`
#' give the model, estimator, version, rubric, signs, centering, population
#' origin, anchor counts and GPCM scale identification. The workflow also
#' describes DFF, drift and testlet settings when available. Check the
#' original literature and the journal's requirements before using the draft.
#'
#' The report includes available agreement, conditional expected agreement,
#' reliability, anchor constraints and displacement, purification, design
#' connectivity and multivariate G-study results. For free facet levels the
#' homogeneity test uses their joint model covariance. Check the test status
#' and reason separately from descriptive reliability. Group displacement estimates a one-step
#' common location shift holding other measures fixed. Request the tables
#' and metadata using `summary(wf, reference_plan = ..., fair_level = ...)`.
#'
#' For sharing, replace identifying labels before fitting. Review identifiers,
#' examples and unexpected ratings even if you omit the cards. Word splits
#' wide tables with repeated identifiers and uses the selected Infit basis.
#' The overall Word report gives brief individual notes when requested.
#' Check page breaks in the destination editor.
#' }
#' \subsection{Scoring batches and reproducibility}{
#' For a batch use only `format`, `file`, `title`, `digits` and `style`.
#' The report shows WLE for ordinary fits or EAP for testlet fits,
#' conditional uncertainty, status, rating row events and a reproducibility
#' manifest. Check requested cut points in logits and sensitivity to
#' omitting each level when available. Workflow Fair(M) cutoffs use rubric
#' points.
#'
#' The manifest distinguishes `calibration_mfrmr`, `group_refit_mfrmr`
#' for a separate rater split when used, and `report_mfrmr`. A missing
#' version is labeled `unknown`. When variance components are available,
#' assessment reports give `g_study_mfrmr` and `g_study_method`.
#' }
#' @seealso [format_mfrm_table()] for one table and [augment()] for
#'   the rating records behind unexpected scores.
#' @examples
#' d <- load_mfrmr_data("example_core")
#' basic <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
#'                        rating_min = 1, rating_max = 4)
#' # Read the opening of one rater's card before sharing any feedback.
#' card <- render_mfrm_report(basic, rater = "R01")
#' cat(head(strsplit(card, "\n", fixed = TRUE)[[1]], 7), sep = "\n")
#'
#' # For a group comparison, specify the population model before fitting.
#' p <- unique(d[c("Person", "Group")])
#' # Synthetic pre-scores with the same range but different group means.
#' p$X <- rep(c(-1.5, -.5, .5, 1.5, -1.5, -.5), length.out = nrow(p))
#' p$X[p$Group == "B"] <- -p$X[p$Group == "B"]
#' wf <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
#'   method = "MML", rating_min = 1, rating_max = 4,
#'   measure = list(person_data = p, population_formula = ~ X * Group))
#' request <- list(group = "Group", covariate = "X", at = c(-1, 0, 1, 2),
#'   reference = "A", standardize = c(1, 2, 3, 0), support_radius = .5,
#'   primary = "standardized", adjust = "bonferroni")
#' md <- render_mfrm_report(wf, format = "markdown", group_contrasts = request,
#'                          contrast_se_type = "sandwich")
#' # In summary(), se_type selects the covariance for these contrasts.
#' # In the report, contrast_se_type selects it separately from parameter tables.
#' s <- summary(wf, group_contrasts = request, se_type = "sandwich")
#' gaps <- s$report_tables[["Latent group contrasts"]]
#' stopifnot(is.data.frame(gaps), nrow(gaps) == 6L, sum(gaps$Primary) == 1L)
#' gaps[c("Target", "X", "Estimate", "SE", "Status", "Primary")]
#' # Check the sign, family size and withheld point before quoting the gap.
#' lines <- strsplit(md, "\n", fixed = TRUE)[[1]]
#' grep("Latent ability difference|comparisons,|Primary comparison", lines,
#'      value = TRUE)
#' # X = 2 is outside both groups. Its zero weight keeps the primary
#' # comparison available. The interval still includes zero.
#' tmp_html <- tempfile(tmpdir = tempdir(), fileext = ".html")
#' render_mfrm_report(wf, format = "html", file = tmp_html,
#'                    group_contrasts = request, contrast_se_type = "sandwich")
#' stopifnot(file.size(tmp_html) > 0)
#' unlink(tmp_html)
#' @export
render_mfrm_report <- function(x,
                               format = c("markdown", "html", "docx"),
                               file = NULL,
                               title = "Many-Facet Measurement, Generalizability, and Rater Audit Report",
                               include_rater_cards = TRUE,
                               max_unexpected = 10L,
                               digits = 3L,
                               rater = NULL,
                               criterion_facet = NULL,
                               reference_plan = NULL,
                               fair_level = 0.95,
                               se_type = NULL, level = 0.95, facet_contrasts = NULL,
                               contrast_facet = NULL, response_id = NULL, contrast_se_type = NULL, tolerance = NULL,
                               population_alternative = NULL, conf.level = NULL,
                               style = c("apa", "default"),
                               include_plots = FALSE, group_contrasts = NULL) {
  style <- match.arg(style)
  if (!is.logical(include_plots) || is.object(include_plots) || !is.null(dim(include_plots)) ||
      length(include_plots) != 1L || is.na(include_plots)) {
    stop("`include_plots` must be TRUE or FALSE.", call. = FALSE)
  }
  level_supplied <- !missing(level)
  alias_supplied <- !missing(conf.level) && !is.null(conf.level)
  level <- .mfrm_resolve_level(level, conf.level, "conf.level",
    level_supplied = level_supplied, alias_supplied = alias_supplied)
  if (inherits(x, "mfrm_scoring_batch")) {
    if (!missing(rater) || !missing(criterion_facet) || !missing(reference_plan) ||
        !missing(fair_level) || !missing(se_type) || level_supplied || !missing(conf.level) ||
        !missing(include_rater_cards) || !missing(max_unexpected) ||
        !missing(facet_contrasts) || !missing(contrast_facet) || !missing(response_id) ||
        !missing(contrast_se_type) || !missing(tolerance) || !missing(population_alternative) ||
        !is.null(group_contrasts))
      stop("Scoring batch reports accept format, file, title, digits, and style.", call. = FALSE)
    if (isTRUE(include_plots))
      stop("`include_plots = TRUE` is not supported for scoring batch reports.", call. = FALSE)
    if (!identical(.mfrm_sha256(x$scores), x$manifest[["scores_sha256"]]))
      stop("Scores differ from the recorded SHA-256.", call. = FALSE)
    if (missing(title)) title <- "Fixed-calibration scoring report"
    cal_note <- if (!identical(x$manifest[["calibration_readiness"]], "ready")) {
      reasons <- x$manifest[["calibration_readiness_reasons"]]
      if (grepl("repeated_rating_cells_require_review", reasons, fixed = TRUE) &&
          any(is.finite(x$scores$Estimate)))
        stop("The calibration has unresolved repeated ratings. Review and rescore before reporting.", call. = FALSE)
      sprintf(" Calibration readiness is `%s`%s.", x$manifest[["calibration_readiness"]],
              if (!is.na(reasons) && nzchar(reasons)) paste0(" (", reasons, ")") else "")
    } else ""
    method_label <- x$manifest[["scoring_method"]] %||% "WLE"
    review <- if ("scoring_person_record_hold" %in% names(x$manifest))
      sprintf("SEs, categories and change comparisons withheld after rating record review (%s) for calibration",
              x$manifest[["scoring_person_record_hold"]]) else "SEs condition on calibration"
    note <- sprintf("%s of %s incoming ratings were retained for %s scoring. %s %s.%s",
                    x$manifest[["scoring_retained_rows"]], x$manifest[["scoring_input_rows"]],
                    method_label, review, .tidymfrm_md_code(x$manifest[["bundle_version"]]), cal_note)
    if (identical(method_label, "WLE") &&
        (grepl(.mfrm_weight_review, x$manifest["calibration_readiness_reasons"], fixed = TRUE) ||
         any(x$row_events$Reason == "nonunit_weight"))) {
      if (!identical(unname(x$manifest["scoring_weight_review"]), "point_only"))
        stop("This batch predates weight review. Rescore incoming ratings with score_mfrm_bundle().", call. = FALSE)
      note <- c(note, "Nonunit observation weights restrict affected scores to descriptive use. Their SEs, categories and change comparisons are withheld.")
    }
    if (any(x$row_events$Reason == "repeated_cell")) {
      if (!any(grepl("repeated_rating_cells_require_review", x$scores$Status)) &&
          any(is.finite(x$scores$Estimate)))
        stop("This batch predates repeat review. Rescore incoming ratings with score_mfrm_bundle().", call. = FALSE)
      note <- c(note, "Repeated rating cells were retained in the audit. Scores and decisions for affected people are withheld pending review.")
    } else if (any(x$row_events$Reason == "independent_repeat")) {
      note <- c(note, "The calibration treats repeated rating cells as independent occasions. Verify this assumption for the incoming ratings.")
    }
    direction <- attr(x$scores, "direction", exact = TRUE)
    lower <- identical(direction$decision, "lower")
    if (!is.null(direction)) {
      endpoints <- attr(x$scores, "rating_endpoints", exact = TRUE)
      info <- .mfrm_direction_text(direction, endpoints)
      note <- c(note, info[1:2], if (direction$decision == "none") info[3] else
        if (is.null(x$cut_scores)) "No classification cuts were supplied." else
          paste("At each logit cut, the passing side is at or", if (lower) "below." else "above."))
    }
    tables <- list("Person scores (logits)" = x$scores)
    checks <- x[intersect(c("cut_scores", "leave_one_out", "cut_unit", "influence", "influence_summary"), names(x))]
    if (length(checks) || "decision_sha256" %in% names(x$manifest)) {
      if (!identical(.mfrm_sha256(checks), unname(x$manifest["decision_sha256"])))
        stop("Decision results differ from the recorded SHA-256.", call. = FALSE)
      if (!is.null(x$cut_scores))
        note <- c(note, paste0(method_label, " cuts in logits (use unrounded scores, equality enters the ",
                              if (lower) "lower" else "higher", " category): ",
                              paste(format(x$cut_scores, digits = 15, trim = TRUE), collapse = ", "), "."))
      if (!is.null(x$leave_one_out)) {
        note <- c(note, paste("Omit each level of", .tidymfrm_md_code(x$leave_one_out),
          "in turn, holding calibration fixed. Counts include only affected people. Review changes and unavailable comparisons before acting."))
        tables[["Score sensitivity by omitted level"]] <- x$influence_summary
      }
    }
    tables[["Rating row events"]] <- x$row_events
    tables[["Reproducibility manifest"]] <- .mfrm_report_manifest(x$manifest)
    return(.mfrm_render_table_report(note, tables, match.arg(format), file, title, digits, style = style))
  }
  if (!inherits(x, "tidymfrm")) {
    stop("`x` must be a `tidymfrm` object created by `mfrm_analysis()` or `mfrm_workflow()`.", call. = FALSE)
  }
  if (!is.null(tolerance) && is.null(facet_contrasts)) stop("Supply facet_contrasts with tolerance.", call. = FALSE)
  if (!is.null(population_alternative) && is.null(facet_contrasts))
    stop("Supply facet_contrasts with population_alternative.", call. = FALSE)
  if (!is.null(facet_contrasts) && !is.null(rater))
    stop("Supply facet_contrasts to the assessment report.", call. = FALSE)
  if (!is.null(group_contrasts) && (!is.null(rater) || is.null(x$fit)))
    stop("Supply group_contrasts to a fitted assessment report.", call. = FALSE)
  x <- .tidymfrm_refresh(x, separate_dff = !is.null(rater))
  format <- match.arg(format)
  max_unexpected <- .mfrm_validate_count(max_unexpected, "max_unexpected", lower = 0L)
  basis <- if (!is.null(se_type)) match.arg(se_type, c("model", "real", "sandwich")) else "model"
  contrast_basis <- if (!is.null(contrast_se_type)) {
    match.arg(contrast_se_type, c("model", "sandwich"))
  } else if (identical(basis, "sandwich")) {
    "sandwich"
  } else {
    "model"
  }
  intervals <- list()
  if (!is.null(se_type) || level_supplied || alias_supplied) {
    if (is.null(x$fit)) stop("A fitted calibration is required to report parameter intervals.", call. = FALSE)
    parts <- c("facets", if (is.null(rater) && basis != "real") c("steps", if (NROW(x$fit$slopes)) "slopes"))
    for (part in parts) {
      table <- .mfrm_labeled_parameter_table(x$fit, part, basis, level)
      if (!is.null(rater)) table <- table[table$Group == x$spec$rater_facet & table$Level == rater, , drop = FALSE]
      heading <- paste(switch(part, facets = "Facet location", steps = "Step threshold", slopes = "Discrimination"),
                       "intervals", paste0("(", .mfrm_se_label(x$fit, part, basis), ")"))
      intervals[[heading]] <- table
    }
  }
  manifest <- x$fit$provenance$manifest
  if (!is.null(x$fit)) {
    manifest["calibration_mfrmr"] <- .mfrm_calibration_version(x$fit)
    if (length(x$diagnostics[["withheld_cuts"]]) || NROW(x$diagnostics$decisions))
      manifest["min_obs_for_decision"] <- as.character(x$diagnostics[["min_obs_for_decision"]] %||% "unknown")
  }
  if (!is.null(rater)) {
    intervals[["Reproducibility manifest"]] <- .mfrm_report_manifest(manifest)
    if (!is.null(reference_plan)) {
      stop("Supply reference_plan to the assessment report. Use the rater card for the fitted rater's Fair(M).", call. = FALSE)
    }
    if (missing(title)) title <- "Individual rater feedback"
    return(.mfrm_render_rater_card(x, rater, criterion_facet, max_unexpected, format, file, title, digits,
                                   intervals, style = style))
  }
  conn <- x$connectivity
  sp <- x$spec
  grades <- sp$rating_levels %||% if (is.null(x$fit)) {
    data <- .mfrm_recode_fit_input(x$data, sp$person, sp$facets, sp$score, sp$missing_codes)
    c(sp$rating_min %||% min(as.numeric(data[[sp$score]]), na.rm = TRUE),
      sp$rating_max %||% max(as.numeric(data[[sp$score]]), na.rm = TRUE))
  } else .mfrm_rating_values(x$fit)
  rmin <- min(grades)
  rmax <- max(grades)
  if (!is.null(facet_contrasts) && is.null(x$fit)) stop("Fit the measurement model before requesting contrasts.", call. = FALSE)
  if (is.null(contrast_facet)) .mfrm_contrast_target(x$fit, facet_contrasts, "contrast_facet")
  fit_summary <- if (!is.null(x$fit)) summary(x$fit, facet_contrasts = facet_contrasts,
    contrast_facet = contrast_facet %||% x$spec$rater_facet, response_id = response_id,
    level = level, se_type = contrast_basis, tolerance = tolerance,
    population_alternative = population_alternative)
  readiness <- fit_summary$readiness
  model_label <- if (!is.null(fit_summary)) .tidymfrm_model_label(x$fit, fit_summary)
  calibration <- if (is.null(readiness)) {
    "No calibration result is attached. Run step_mfrm_measure() to estimate the measures."
  } else if (isTRUE(readiness$ready)) {
    sprintf("The %s calibration passed numerical checks. Review model fit and rating design before interpreting intervals.", model_label)
  } else {
    reason <- if (length(readiness$reason_codes)) paste0(" (", paste(readiness$reason_codes, collapse = ", "), ")") else ""
    sprintf("Inference readiness is %s%s for the %s calibration.",
            readiness$status, reason, model_label)
  }
  plan <- .tidymfrm_plan_overview(x$gtheory, digits)
  if (!is.null(x$gtheory)) {
    n_used <- x$gtheory$design$source_rows %||% x$gtheory$n_obs
    if (!is.null(x$gtheory$design$facet_roles))
      plan$notes <- c(x$gtheory$design$score_convention, plan$notes)
    n_input <- x$gtheory$input_rows %||% nrow(x$data)
    plan$notes <- c(sprintf("The G-Study used %d of %d input rows. It omitted %d rows incomplete for its selected identifiers or scores. Source: %s.",
                            n_used, n_input, n_input - n_used, x$gtheory$input_source %||% "ratings"), plan$notes)
    if (!is.null(x$fit) && (n_used != x$fit$n_obs || !is.null(x$fit$encoding$weight_col)))
      plan$notes <- c(plan$notes, sprintf(paste(
        "Measurement retained %d ratings. The G-Study used %d rows independently of calibration weights.",
        "To use the same rows, pass the retained ratings as g_data."), x$fit$n_obs, n_used))
  } else if (!is.null(x$gtheory_reason)) {
    plan$notes <- paste("G-Study unavailable:", x$gtheory_reason)
  }
  if (!is.null(x$bootstrap_reason)) {
    calibration <- c(calibration, paste("Bootstrap review:", x$bootstrap_reason))
  }
  if (!is.null(x[["drift_reason"]])) {
    calibration <- c(calibration, paste("Dynamic drift:", x[["drift_reason"]]))
  }
  dg <- x$diagnostics
  review <- "No rater review is attached. Run step_mfrm_diagnose() after calibration."
  unexpected <- NULL
  if (!is.null(dg)) {
    review <- c(.tidymfrm_rater_note(dg$raters),
                dg[["dff_reason"]],
                .mfrm_residual_note(.tidymfrm_obs_col(dg$observations, "UnexpectedFlag")),
                .mfrm_fit_rule_note(dg$fit_rules),
                if (!isTRUE(dg$readiness$ready)) "Use residuals only to review this provisional calibration.",
                "Review the score record and rubric before taking action.")
    review <- c(review,
      sprintf(paste("The selected screen uses %s Infit MnSq outside %s and absolute Infit ZSTD >= %s.",
                    "These are screening settings. A result of 'No flag' does not establish scoring quality.",
                    "A flag alone does not justify removing a rater."),
              if (identical(dg$fit_method, "posterior")) "posterior-integrated" else "plug-in",
              .mfrm_screen_band(dg$mnsq_range), .mfrm_screen_number(dg$zstd_limit, 1L)),
      if (isTRUE(dg$readiness$ready))
        .mfrm_infit_rounding_note(dg$raters, dg$fit_method, dg$mnsq_range, dg$zstd_limit, digits),
      .mfrm_location_note(dg$raters))
    if (NROW(dg$bias$pairwise))
      review <- c(review, sprintf("Pairwise p-value adjustment method is %s.",
                                 dg$bias$p_adjust %||% "unrecorded"))
    if (!is.null(dg$bias_reason)) review <- c(review, paste("Pairwise bias screening is unavailable.", dg$bias_reason))
    if (nrow(dg$unexpected) && max_unexpected > 0L) {
      mc_u <- attr(dg$observations, "metric_cols", exact = TRUE)
      attr(dg$unexpected, "metric_cols") <- mc_u
      m_cols <- vapply(c("Observed", "Expected", "StdResidual", "ObsProb"),
                       function(k) .tidymfrm_obs_col_name(dg$unexpected, k), character(1))
      unexpected <- .tidymfrm_case_rows(dg$unexpected, c(sp$person, sp$facets, m_cols), as.integer(max_unexpected))
    }
  }
  design <- sprintf("%d complete ratings across %d persons. The graph across all facets has %d connected subset(s).",
                    conn$n_obs, conn$n_person, conn$n_subsets)
  if (nrow(x$data) > conn$n_obs) design <- paste(design, sprintf(
    "%d input rows were omitted from the connectivity check.", nrow(x$data) - conn$n_obs))
  anchors <- if (!is.null(x$fit)) {
    enc <- x$fit$encoding
    fixed <- sum(vapply(enc$anchor_fixed, function(a) sum(a == 1L), integer(1)))
    fixed <- fixed + sum(is.finite(enc$person_anchor))
    if (fixed || NROW(enc$group_anchors)) {
      sprintf("Calibration includes %d fixed elements and %d group anchor row(s).",
              fixed, NROW(enc$group_anchors))
    }
  }
  scale_note <- if (!is.null(x$fit)) {
    uncentered <- enc$base_facets[seq_along(enc$base_facets) %in% which(enc$facet_noncenter == 1L)]
    positive <- unique(x$fit$facets$Facet[x$fit$facets$Sign > 0])
    c(if (length(uncentered)) paste("Uncentered facets:", paste(uncentered, collapse = ", "))
      else "Non-person facet locations use centering constraints. See the calibration settings for anchor and centering details.",
      if (length(enc$person_anchor))
        sprintf("The calibration holds %d supplied ability values fixed. Rater contrasts and their intervals condition on those benchmarks.",
                sum(is.finite(enc$person_anchor))),
      if (length(positive)) paste("Higher locations predict higher ratings for positively oriented facets:",
                                  paste(positive, collapse = ", ")),
      if (any(x$fit$facets$Sign < 0, na.rm = TRUE))
        "For negative facet signs, higher locations predict lower ratings, holding other effects constant.")
  }
  if (!is.null(dg)) {
    rt <- .mfrm_observed_facet_report(enc, dg$raters)
    scale_note <- c(scale_note, .mfrm_fair_report_note)
  }
  score_columns <- c("Level", "SDScore", "ObservedMin", "ObservedMax", "AtMinimum", "AtMaximum", "ScorePattern")
  scale_note <- c(scale_note, fit_summary$slope_note)
  slope_columns <- c("Facet", "Level", "Estimate", "ModelSE", "SandwichSE", "FamilyGM",
                     "RelativeSlope", "ScaleConstraint", "Formula", "InferenceStatus", "InferenceReason")
  metadata <- .mfrm_report_metadata(x, fit_summary)
  report_tables <- .mfrm_report_tables(x, reference_plan, fair_level)
  group_overview <- refit <- gaps <- NULL
  if (!is.null(group_contrasts)) {
    gaps <- .mfrm_requested_groups(x$fit, group_contrasts, level, contrast_basis, sp$rater_facet)
    group_overview <- .mfrm_group_overview(gaps, digits)
    refit <- attr(gaps, "refit_manifest", exact = TRUE)
    report_tables <- c(report_tables, .mfrm_group_tables(gaps))
  }
  if (!is.null(fit_summary$contrasts)) {
    ct_tables <- .mfrm_contrast_tables(fit_summary$contrasts)
    # Keep the decision beside the reason in rendered reports. The full
    # table remains available in summary(workflow) and spreadsheet exports.
    ct <- ct_tables[["Main facet contrasts"]]
    display <- intersect(c("Facet", "Contrast", "Decision", "Interpretation", "Estimate", "SE",
                           "Lower", "Upper", "ToleranceLower", "ToleranceUpper"), names(ct))
    if ("WithinPersonSupport" %in% names(ct))
      display <- c(display, "SharedPersons", "ComparedPersons")
    context <- c("Contrast", "Status", intersect(c("WithinPersonSupport", "SinglePerson"), names(ct)), "LinkBasis", "NextCheck")
    ct_tables[["Main facet contrasts"]] <- ct[display]
    extra <- setdiff(names(ct), c(display, context, "NonuniqueValue"))
    ct_tables <- c(ct_tables[1L], list("Contrast checks" = ct[context],
                   "Contrast details" = ct[c("Contrast", extra)]), ct_tables[-1L])
    ct_basis <- fit_summary$contrasts$design$CovarianceBasis[1L]
    names(ct_tables)[names(ct_tables) == "Main facet contrasts"] <-
      sprintf("Main facet contrasts (%s covariance)", ct_basis)
    names(ct_tables)[names(ct_tables) == "Contrast covariance"] <-
      sprintf("Contrast covariance (%s)", ct_basis)
    report_tables <- c(report_tables, ct_tables)
  }
  notes <- c(metadata$notes, if (format == "docx") scale_note,
    if (!is.null(group_contrasts))
      paste("Latent group contrasts are focal minus reference in logits.",
            if (identical(attr(gaps, "basis", exact = TRUE)$Adjustment, "bonferroni"))
              "Bonferroni intervals apply to the requested family of comparisons."
            else "Pointwise intervals do not guarantee simultaneous coverage.",
            "same_x compares at X, standardized uses common weights and group_means includes",
            "each group's observed covariate distribution. Extrapolated comparisons are withheld.",
            "Inference conditions on observed covariates and the specified rater panel."),
    .mfrm_bias_screen_note(dg[["bias"]]),
    if (length(intervals) && !is.null(fit_summary$contrasts))
      sprintf("Individual parameter intervals use %s; signed facet contrasts use %s covariance.",
              .mfrm_se_label(x$fit, "facets", basis), fit_summary$contrasts$design$CovarianceBasis[1L]),
    if (NROW(report_tables[["Separation, strata, and fixed-effect homogeneity"]]))
      "Homogeneity compares free facet locations using their joint model covariance. Wald p-values are asymptotic. Person scores have no such test. See InferenceReason for withheld tests.",
    if (NROW(report_tables[["Expected agreement and model-based kappa"]]))
      "Model-based agreement assumes independent ratings conditional on each fitted person's primary score and the fitted facets. Its exact kappa uses expected exact agreement on the same pairs.",
    if (NROW(report_tables[["Anchor displacement"]]))
      "Displacement is a one-step conditional change of a location or common group shift. Other measures stay fixed. ConditionalSE uses local information.",
    if (NROW(report_tables[["Linked benchmark comparison"]]))
      "Benchmark change is calculated on the stable reference anchored scale. Its standard error is conditional on the baseline calibration.",
    if (NROW(report_tables[["Common-plan Fair Average"]]))
      "Common-plan intervals transform normal ability bounds with calibration and ratings plan held fixed. EAP uses a conditional normal posterior approximation.",
    if (NROW(report_tables[["Effective weights at observed rating counts"]]))
      "Effective weights use the observed harmonic facet counts. A non-positive or invalid target covariance has no reported weights.",
    if (NROW(report_tables[["Assignment gaps by facet level"]]))
      paste("AbsentCells have no matching input row. ExcludedCells have matching rows but none usable.",
            "MissingExpectedRate divides their sum by ExpectedCells. Each facet describes the same assignments."),
    if (NROW(report_tables[["Rating network robustness"]]))
      "Rating network statistics describe observed assignments with one edge per person-rater pair.")
  events <- x$fit$encoding$row_events
  event_counts <- if (NROW(events)) {
    column <- ifelse(is.na(events$Column), "(person-facet cell)", events$Column)
    stats::aggregate(list(Rows = events$InputRow),
      list(Column = column, Reason = events$Reason, Retained = events$Retained), length)
  }
  dff <- .tidymfrm_dff_summary(dg)
  ov <- dff$overview
  dff_counts <- if (NROW(dg$dff_row_usage))
    as.data.frame(table(Usage = dg$dff_row_usage$Usage), responseName = "Ratings", stringsAsFactors = FALSE)
  pairs <- dg$bias$pairwise
  tested <- is.finite(pairs$pValue) & is.finite(pairs$t)
  withheld <- if (any(!tested)) {
    reasons <- pairs$InferenceReason[!tested] %||% rep("", sum(!tested))
    reasons[is.na(reasons) | !nzchar(reasons)] <- "test_statistic_unavailable"
    as.data.frame(table(Reason = reasons), responseName = "Contrasts", stringsAsFactors = FALSE)
  }
  panel <- if (isTRUE(x$fit$method %in% c("JML", "JML_jeffreys")) && NROW(fit_summary$panel_size))
    list("Retained ratings per person" = fit_summary$panel_size)
  details <- c(list("Calibration methods" = metadata$calibration), panel, intervals, report_tables, list(
    "Anchor constraints" = .mfrm_anchor_constraints_table(x$fit),
    "GMFRM Discrimination Parameters" = fit_summary$slopes[, slope_columns, drop = FALSE],
    "Reproducibility manifest" = .mfrm_report_manifest(
      c(manifest, .mfrm_gstudy_provenance(x$gtheory)), refit),
    "Calibration input row events" = event_counts,
    "Withheld pairwise contrasts" = withheld,
    "DFF rating selection" = dff_counts,
    "DFF comparison" = if (NROW(ov)) {
      cols_ov <- intersect(c("Method", "Facet", "Group", "Design", "GroupCount", "Groups",
                             "Reference", "Focal", "ContrastUnit", "MinObs"), names(ov))
      ov[cols_ov]
    },
    "DFF purification and anchors" = .mfrm_dff_purification_table(dg),
    "DFF dependence review" = if (isTRUE(ov$RepeatedLevels > 0L))
      data.frame(RepeatedLevels = ov$RepeatedLevels, Policy = ov$RepeatedPolicy,
                 Review = .mfrm_dff_dependence_note(ov)),
    "DFF direction" = if (length(dg$dff_settings$sign_note)) data.frame(Contrast = dg$dff_settings$sign_note),
    "DFF matching" = if (length(.mfrm_dff_matching_note(ov)))
      data.frame(Review = .mfrm_dff_matching_note(ov)),
    "DFF eligibility by rater" = dg$dff_eligibility,
    "DFF primary tests" = if (NROW(ov)) ov[c("ElementsTotal", "ElementsExcluded", "ElementsUnavailable",
        "ElementsTested", "Flagged", "Adjustment", "AdjustmentN")],
    "DFF review by rater" = dff$review,
    "DFF decisions by rater" = dff$screening,
    "MH persons by group" = dff$mh_persons,
    "Dynamic Markov Rater Drift Summary" = if (!is.null(x[["drift"]])) as.data.frame(x[["drift"]], component = "severity"),
    "Differential Facet Functioning (DFF) Group Screening" = dg$dff,
    "DFF Pairwise Follow-Up Contrasts" = dg$dff_pairwise,
    "Observed Score Range and Endpoint Counts by Rater" = dg$raters[, score_columns, drop = FALSE],
    "Observed Rating Counts by Rater and Category" = dg$category_counts
  ))
  roster <- x$planned_coverage
  roster_note <- if (NROW(roster)) {
    sprintf("Planned roster: %d expected cells, %d not observed, %d observed outside the roster.",
            roster$ExpectedCells, roster$MissingExpectedCells, roster$UnexpectedObservedCells)
  }
  lead <- if (!is.null(fit_summary$contrasts)) {
    msg <- .mfrm_contrast_message(ct)
    if ("Decision" %in% names(ct))
      msg <- sprintf("%s Tolerance [%s, %s] logits.", msg, ct$ToleranceLower[1L], ct$ToleranceUpper[1L])
    if (nrow(ct) == 1L && identical(ct$Facet, sp$rater_facet) && ct$Status == "provided") {
      weights <- fit_summary$contrasts$weights[1L, ]
      pair <- weights[weights != 0]
      if (identical(sort(unname(pair)), c(-1, 1)) &&
          all(grepl("^[[:alnum:] ._-]+$", names(pair)))) {
        direction <- if (ct$FacetSign < 0) "predicted to assign lower ratings" else "predicted to assign higher ratings"
        msg <- c(msg, sprintf("%s minus %s = %.*f logits (%g%% individual CI [%.*f, %.*f]). A positive value means the first rater is %s.",
          names(pair)[pair > 0], names(pair)[pair < 0], digits, ct$Estimate,
          100 * ct$Level, digits, ct$Lower, digits, ct$Upper, direction),
          .mfrm_contrast_context(ct))
        msg <- msg[nzchar(msg)]
      }
    }
    sensitivity <- fit_summary$contrasts$population_sensitivity
    if (NROW(sensitivity)) {
      msg <- c(msg, sprintf("Changing the population model reversed %d of %d comparable contrast signs. See Population sensitivity for alternative minus original estimates.",
        sum(sensitivity$SignReversed, na.rm = TRUE), sum(!is.na(sensitivity$SignReversed))))
    }
    msg
  }
  linkage <- .tidymfrm_linkage_notes(x)
  cut_note <- .tidymfrm_cut_note(dg$decisions, x$fit)
  group_note <- NULL
  if (NROW(dff$review)) {
    review[1L] <- paste(if (is.null(x$fit[["direction"]])) "Fit and severity -" else "Fit and location -", review[1L])
    counts <- table(dff$review$Decision)
    group_note <- paste(if (is.null(x$fit[["direction"]])) "Rater severity across groups (DFF) -" else "Rater location across groups (DFF) -", paste(names(counts), counts, collapse = ", "))
    if (!is.finite(ov$ElementsExcluded))
      group_note <- paste(group_note, "(exclusion counts unavailable)")
    group_note <- paste0(group_note, ". See DFF review by rater.")
  }
  nb <- fit_summary$near_boundary
  nb_note <- if (is.data.frame(nb) && nrow(nb) > 0L) {
    sprintf("Near-boundary concentration: %s. Extreme estimates can distort the sum-to-zero origin, Fair(M), and pass rates; verify these ratings and consider sensitivity analysis.",
            paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                  collapse = ", "))
  }
  start_here <- c(.mfrm_workflow_direction(x), .tidymfrm_migration(x)$notes, cut_note, nb_note, .tidymfrm_review_note(x, readiness),
                  if (isFALSE(readiness$ready))
                    "Use the fitted values for diagnosis only. Defer rater judgments and check each planned comparison separately.",
                  group_overview, lead, design,
                  if (length(linkage) > 1L) linkage,
                  if (!isFALSE(readiness$ready)) calibration, fit_summary$population$fixed_assumption$note,
                  fit_summary$inference_scope, review[1L], group_note,
                  .tidymfrm_small_panel_note(dg),
                  if (!is.null(dg)) review[2L])
  interpretation <- unique(c(.mfrm_use_note(report_tables[["Category use by rater"]]), calibration, roster_note, linkage, anchors, plan$notes,
                             review[-1L], notes))
  # The calibration scope already includes the JML scoring note.
  interpretation <- setdiff(interpretation, c(start_here, .mfrm_jml_extreme_note(x$fit)))

  # Use the same identifiable locations in Markdown, HTML and Word tables.
  methods_spec <- if (!is.null(x$fit)) {
    description <- .mfrm_methods_specification_text(x$fit, n_input_rows = nrow(x$data), wf = x,
                                                     readiness = readiness)
    if (length(refit)) description <- paste(description, sprintf(
      paste("The requested latent group contrasts used a separate calibration with group-specific",
            "severities for shared non-anchor raters in mfrmr (version %s).",
            "The sensitivity comparison uses the original calibration as its baseline."),
      refit[["calibration_mfrmr"]]))
    paste(description, sprintf("This report was generated with mfrmr (version %s).", .mfrm_runtime()[["mfrmr"]]))
  } else {
    NULL
  }
  report_figs <- if (isTRUE(include_plots)) .mfrm_report_figures(x, style = style, gaps = gaps) else list()
  if (length(report_figs)) {
    on.exit({
      for (fg in report_figs) if (file.exists(fg$path)) unlink(fg$path)
    }, add = TRUE)
  }
  apa_ref_note <- paste(
    "Reporting follows conventions for frame-of-reference polarity, origin constraints,",
    "and transparency in many-facet Rasch analyses (Linacre, 1994; Eckes, 2015, 2023;",
    "Aryadoust et al., 2021; RULER guideline, Mallinson et al., 2022)."
  )
  if (!is.null(x$fit)) {
    basis <- dg$fit_method %||% .mfrm_resolve_fit_method(x$fit$facets, x$fit$method)
    x$fit$facets <- .mfrm_observed_facet_report(enc, .mfrm_fit_display(fit_summary$facets, basis))
    x$fit$explanatory <- fit_summary$explanatory
    if (!is.null(dg)) {
      rf_sub <- fit_summary$facets[as.character(fit_summary$facets$Facet) == sp$rater_facet, , drop = FALSE]
      if (nrow(rf_sub)) {
        m_rt <- match(as.character(rt$Level), as.character(rf_sub$Level))
        ok_m <- !is.na(m_rt)
        rt$Estimate[ok_m] <- rf_sub$Estimate[m_rt[ok_m]]
        rt$FairM[ok_m] <- rf_sub$FairM[m_rt[ok_m]]
        masked_rt <- ok_m & !is.finite(rf_sub$Estimate[m_rt])
        if (any(masked_rt)) {
          rt$ModelSE[masked_rt] <- NA_real_
          rt$RealSE[masked_rt] <- NA_real_
        }
      }
    }
  }
  reviewing <- isFALSE(readiness$ready)
  if (reviewing) {
    x$fit$facets[c("ModelSE", "RealSE")] <- NA_real_
    x$fit$steps$ModelSE[] <- NA_real_
    if (!is.null(dg)) rt[c("ModelSE", "RealSE")] <- NA_real_
  }
  rt_obs_ids <- if (!is.null(dg)) as.character(dg$observations[[sp$rater_facet]]) else character(0)
  rt_raw_levels <- if (!is.null(dg)) as.character(rt$Level) else character(0)

  if (identical(format, "docx")) {
    if (!requireNamespace("officer", quietly = TRUE)) {
      stop("Install suggested package 'officer' to export `.docx` reports.", call. = FALSE)
    }
    if (is.null(file) || !nzchar(file)) {
      stop("Supply `file` (e.g., `tempfile(tmpdir = tempdir(), fileext = '.docx')`) when `format = 'docx'`.", call. = FALSE)
    }
    doc <- officer::read_docx()
    doc <- officer::body_add_par(doc, title, style = "heading 1")
    if (identical(style, "apa")) {
      doc <- officer::body_add_par(doc, "Executive Summary", style = "heading 2")
      for (note in start_here) doc <- officer::body_add_par(doc, note, style = "Normal")
      doc <- officer::body_add_par(doc, "Method", style = "heading 2")
      if (length(methods_spec)) {
        doc <- officer::body_add_par(doc, "Model Specification and Scale Identification", style = "heading 3")
        doc <- officer::body_add_par(doc, methods_spec, style = "Normal")
      }
      doc <- officer::body_add_par(doc, apa_ref_note, style = "Normal")
      if (length(scale_note)) {
        for (sn in scale_note) doc <- officer::body_add_par(doc, sn, style = "Normal")
      }
      doc <- officer::body_add_par(doc, "Results", style = "heading 2")
      add_apa_core <- .mfrm_docx_writer(digits, prefix = "Table ")
      if (!is.null(x$fit)) {
        doc <- add_apa_core(doc, "Facet Parameter Estimates",
          .mfrm_apa_rename_cols(digits, x$fit$facets[, c("Facet", "Level", "RatingRows", "ObsAvg", "FairM", "Estimate", "ModelSE", "RealSE", "FitBasis", "InfitMnSq")]),
          note = "Estimates are in logits; ModelSE and RealSE reflect conditional standard errors.")
        doc <- add_apa_core(doc, "Category Threshold Estimates",
          .mfrm_apa_rename_cols(digits, x$fit$steps[, c("ScaleLevel", "Step", "Estimate", "ModelSE")]))
        if (!is.null(x$fit$explanatory) && nrow(x$fit$explanatory) > 0L) {
          doc <- add_apa_core(doc, "Explanatory Facet Covariates",
            .mfrm_apa_rename_cols(digits, x$fit$explanatory))
        }
        if (!is.null(x$method_comparison)) {
          doc <- add_apa_core(doc, "Multi-Estimator Sensitivity Check",
            .mfrm_apa_rename_cols(digits, x$method_comparison))
        }
        if (!is.null(x$bootstrap)) {
          doc <- add_apa_core(doc, "Conditional Parametric Bootstrap Facet Uncertainty",
            .mfrm_apa_rename_cols(digits, x$bootstrap))
        }
      }
      if (!is.null(x$gtheory)) {
        doc <- add_apa_core(doc, "Generalizability Study Variance Components",
          .mfrm_apa_rename_cols(digits, tidy(x$gtheory), rename_estimate = FALSE))
        if (NROW(plan$table)) {
          doc <- add_apa_core(doc, "D-Study Plans at the Same Rating Count",
            .mfrm_apa_rename_cols(digits, plan$table, rename_estimate = FALSE))
        }
        doc <- add_apa_core(doc, "Decision Study Candidate Designs",
          .mfrm_apa_rename_cols(digits, x$gtheory$d_study, rename_estimate = FALSE))
      }
      if (!is.null(x$diagnostics)) {
        basis_cols <- if (identical(dg$fit_method, "posterior"))
          c("PostInfitMnSq", "PostInfitZSTD") else c("InfitMnSq", "InfitZSTD")
        for (nm in setdiff(basis_cols, names(rt))) rt[[nm]] <- NA_real_
        doc <- add_apa_core(doc, "Rater Diagnostic Audit",
          .mfrm_apa_rename_cols(digits, rt[, c("Level", "RatingRows", if ("WeightSum" %in% names(rt)) "WeightSum", "ObsAvg", "DiagnosticWeight",
                 "FairM", "Estimate", "ModelSE", "RealSE", basis_cols, "DiagnosticFlag")]),
          note = sprintf("RealSE uses plug-in InfitMnSq. Unavailable rater screens: %d. DiagnosticFlag screens Infit MnSq + |Infit ZSTD| (for combined Infit-or-Outfit MnSq screening without ZSTD gating, see diagnose_mfrm()). p-values are formatted without leading zeros (< .001 when smaller than .001).",
                         sum(is.na(rt$ScreenFlagged))))
        if (any(tested)) {
          eligible <- pairs[tested, , drop = FALSE]
          pw_top <- utils::head(eligible[order(-abs(eligible$t)), , drop = FALSE], 10L)
          doc <- add_apa_core(doc,
            sprintf("Top Pairwise Bias Contrasts (%s)", if (identical(dg$bias$df_method, "facets"))
              "RajuSA-Welch, FACETS df convention" else dg$bias$test_label),
            .mfrm_apa_rename_cols(digits, pw_top[, c("TargetFacet", "TargetLevel", "Context1", "Context2", "Contrast", "ContrastSE", "t", "df", "pValue", "pAdj")]))
        }
        if (NROW(dg$decisions)) doc <- add_apa_core(doc, "Cut-Score Classification Sensitivity",
          .mfrm_apa_rename_cols(digits, dg$decisions))
      }
      core_headings <- Filter(.mfrm_apa_is_core_detail, names(details))
      supp_headings <- setdiff(names(details), core_headings)
      for (heading in core_headings) {
        doc <- add_apa_core(doc, heading,
          .mfrm_apa_rename_cols(digits, details[[heading]], rename_estimate = .mfrm_apa_is_logit_detail(heading)))
      }
      if (length(report_figs)) {
        for (fi in seq_along(report_figs)) {
          fg <- report_figs[[fi]]
          doc <- officer::body_add_par(doc, sprintf("Figure %d", fi), style = "Normal")
          doc <- officer::body_add_par(doc, fg$title, style = "heading 3")
          doc <- officer::body_add_img(doc, src = fg$path, width = 6.2, height = 3.9)
          if (nzchar(fg$note)) doc <- officer::body_add_par(doc, paste("Note.", fg$note), style = "Normal")
        }
      }
      supp_nonempty <- Filter(function(h) NROW(details[[h]]) > 0L, supp_headings)
      if (length(supp_nonempty) || (NROW(unexpected) && max_unexpected > 0L)) {
        doc <- officer::body_add_par(doc, "Appendix: Supplementary Audit Tables", style = "heading 2")
        add_apa_supp <- .mfrm_docx_writer(digits, prefix = "Table S")
        for (heading in supp_nonempty) {
          doc <- add_apa_supp(doc, heading, .mfrm_apa_rename_cols(digits, details[[heading]], rename_estimate = FALSE))
        }
        if (NROW(unexpected) && max_unexpected > 0L) {
          doc <- add_apa_supp(doc, "Unexpected Ratings to Review", unexpected)
        }
      }
      if (isTRUE(include_rater_cards) && !is.null(x$diagnostics) && nrow(rt) > 0L) {
        doc <- officer::body_add_par(doc, "Appendix: Individual Rater Calibration Feedback Cards", style = "heading 2")
        for (i in seq_len(nrow(rt))) {
          doc <- officer::body_add_par(doc, paste("Rater", rt$Level[i], "-", rt$DiagnosticFlag[i]), style = "heading 3")
          doc <- officer::body_add_par(doc, paste("Suggested focus:", rt$RecommendedAction[i]), style = "Normal")
        }
      }
      if (length(interpretation)) {
        doc <- officer::body_add_par(doc, "Methodological Notes and Caveats", style = "heading 2")
        for (note in interpretation) doc <- officer::body_add_par(doc, note, style = "Normal")
      }
      print(doc, target = file)
      return(invisible(file))
    }
    doc <- officer::body_add_par(doc, "Start here", style = "heading 2")
    for (note in start_here) doc <- officer::body_add_par(doc, note, style = "Normal")
    if (length(methods_spec)) {
      doc <- officer::body_add_par(doc, "Model Specification and Scale Identification (Methods Draft)", style = "heading 2")
      doc <- officer::body_add_par(doc, methods_spec, style = "Normal")
    }
    add_table <- .mfrm_docx_writer(digits)
    if (!is.null(x$fit)) {
      doc <- add_table(doc, "Facet Parameter Estimates",
                          x$fit$facets[, c("Facet", "Level", "RatingRows", "ObsAvg", "FairM", "Estimate", "ModelSE", "RealSE", "FitBasis", "InfitMnSq")])
      doc <- add_table(doc, "Andrich Step Thresholds",
                          x$fit$steps[, c("ScaleLevel", "Step", "Estimate", "ModelSE")])
      doc <- add_table(doc, "Conditional Parametric Bootstrap Facet Uncertainty", x$bootstrap)
    }
    if (!is.null(x$gtheory)) {
      doc <- add_table(doc, "G-Study Variance Components", tidy(x$gtheory))
      doc <- add_table(doc, "D-Study plans at the same rating count", plan$table)
      doc <- add_table(doc, "D-Study Projections", x$gtheory$d_study)
    }
    if (!is.null(x$diagnostics)) {
      basis_cols <- if (identical(dg$fit_method, "posterior"))
        c("PostInfitMnSq", "PostInfitZSTD") else c("InfitMnSq", "InfitZSTD")
      for (nm in setdiff(basis_cols, names(rt))) rt[[nm]] <- NA_real_
      doc <- officer::body_add_par(
        doc,
        sprintf("Rater fit basis: %s (RealSE uses plug-in InfitMnSq). DiagnosticFlag screens Infit MnSq + |Infit ZSTD| (and location when >= 6 finite raters); OutfitMnSq/OutfitZSTD are reported for separate outlier inspection (diagnose_mfrm() flags Infit OR Outfit MnSq without ZSTD gating).",
                if (identical(dg$fit_method, "posterior")) "posterior-integrated" else "plug-in"),
        style = "Normal"
      )
      doc <- add_table(doc, "Rater Diagnostic Audit",
                       rt[, c("Level", "RatingRows", if ("WeightSum" %in% names(rt)) "WeightSum", "ObsAvg", "DiagnosticWeight",
                              "FairM", "Estimate", "ModelSE", "RealSE", basis_cols, "DiagnosticFlag")])
      if (NROW(dg$decisions))
        doc <- add_table(doc, "Cut-score sensitivity", dg$decisions)
      if (isTRUE(include_rater_cards) && nrow(rt)) {
        doc <- officer::body_add_par(doc, "Individual Rater Calibration Feedback Cards", style = "heading 2")
        for (i in seq_len(nrow(rt))) {
          doc <- officer::body_add_par(doc, paste("Rater", rt$Level[i], "-", rt$DiagnosticFlag[i]), style = "heading 3")
          doc <- officer::body_add_par(doc, paste("Suggested focus", rt$RecommendedAction[i]))
        }
      }
    }
    for (heading in names(details)) doc <- add_table(doc, heading, details[[heading]])
    doc <- add_table(doc, "Unexpected ratings to review", unexpected)
    if (length(report_figs)) {
      doc <- officer::body_add_par(doc, "Figures", style = "heading 2")
      for (fg in report_figs) {
        doc <- officer::body_add_par(doc, fg$title, style = "heading 3")
        doc <- officer::body_add_img(doc, src = fg$path, width = 6.2, height = 3.9)
        if (nzchar(fg$note)) doc <- officer::body_add_par(doc, fg$note, style = "Normal")
      }
    }
    if (length(interpretation)) {
      doc <- officer::body_add_par(doc, "Interpretation notes", style = "heading 2")
      for (note in interpretation) doc <- officer::body_add_par(doc, note, style = "Normal")
    }
    print(doc, target = file)
    return(invisible(file))
  }

  if (!is.null(x$diagnostics)) {
    fm_lbl <- if (identical(dg$fit_method, "posterior")) {
      "posterior-integrated"
    } else {
      "point-estimate plug-in"
    }
  }
  add_cards <- function(sec) {
    for (i in seq_len(nrow(rt))) {
      r_id <- rt$Level[i]
      rows_scored <- sprintf("- **Ratings scored**: %d%s", rt$RatingRows[i],
        if ("WeightSum" %in% names(rt)) paste0(" (weight sum = ", format(rt$WeightSum[i], trim = TRUE), ")") else "")
      if (reviewing) {
        obs_avg <- rt$ObsAvg[i]
        sec <- c(sec, sprintf("### Rater %s -- Review required", .tidymfrm_md_code(r_id)),
                 sprintf("%s (observed average = %.2f).", rows_scored, obs_avg),
                 paste("-", rt$RecommendedAction[i]), "")
        next
      }
      r_pos_i <- ("Sign" %in% names(rt)) && is.finite(rt$Sign[i]) && (rt$Sign[i] > 0)
      rows <- rt_obs_ids == rt_raw_levels[i]
      residual_note <- .mfrm_residual_note(.tidymfrm_obs_col(dg$observations, "UnexpectedFlag")[rows])
      cons_line <- sprintf(
        "- **Consistency (%s)**: `Infit MnSq = %.3f` (`ZSTD = %.2f`), `Outfit MnSq = %.3f` (`ZSTD = %.2f`).",
        fm_lbl, rt$InfitMnSq[i], rt$InfitZSTD[i], rt$OutfitMnSq[i], rt$OutfitZSTD[i])
      sec <- c(
        sec,
        sprintf("### Rater %s -- %s", .tidymfrm_md_code(r_id), rt$DiagnosticFlag[i]),
        sprintf("%s (Observed average = %.2f, model-adjusted `Fair(M)` = %.2f).",
                rows_scored, rt$ObsAvg[i], rt$FairM[i]),
        sprintf(if (!is.null(x[["fit"]][["direction"]])) {
          "- **Rater location** %.3f logits (ModelSE = %.3f, RealSE = %.3f). See the rating direction above."
        } else if (r_pos_i) {
          "- **Leniency (`Sign = +1`)**: %.3f logits on the fitted scale (`ModelSE = %.3f`, `RealSE = %.3f`). Higher values indicate more lenient ratings."
        } else {
          "- **Severity**: %.3f logits on the fitted scale (`ModelSE = %.3f`, `RealSE = %.3f`). Higher values indicate stricter ratings."
        }, rt$Estimate[i], rt$ModelSE[i], rt$RealSE[i]),
        cons_line,
        sprintf("- **Suggested focus**: %s %s", rt$RecommendedAction[i], residual_note),
        ""
      )
    }
    sec
  }
  add_figures <- function(sec) {
    fig_dir <- if (identical(format, "markdown") && !is.null(file)) {
      paste0(tools::file_path_sans_ext(file), "_files")
    } else NULL
    if (!is.null(fig_dir)) dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
    for (fi in seq_along(report_figs)) {
      fg <- report_figs[[fi]]
      src <- if (!is.null(fig_dir)) {
        dest <- file.path(fig_dir, sprintf("figure-%d.png", fi))
        file.copy(fg$path, dest, overwrite = TRUE)
        file.path(basename(fig_dir), sprintf("figure-%d.png", fi))
      } else {
        raw_b <- readBin(fg$path, what = "raw", n = file.info(fg$path)$size)
        paste0("data:image/png;base64,", .mfrm_base64_encode(raw_b))
      }
      if (identical(style, "apa")) {
        sec <- c(sec, sprintf("**Figure %d**", fi), "", sprintf("*%s*", fg$title), "",
                 sprintf("![%s](%s)", fg$alt, src), "")
        if (nzchar(fg$note)) sec <- c(sec, sprintf("*Note.* %s", fg$note), "")
      } else {
        sec <- c(sec, paste0("### ", fg$title), "", sprintf("![%s](%s)", fg$alt, src), "")
        if (nzchar(fg$note)) sec <- c(sec, fg$note, "")
      }
    }
    sec
  }
  # Rendering both styles would also profile REML intervals and write figures twice.
  if (identical(style, "default")) {
    sec <- c(paste0("# ", title), "", "## Start here", "", paste0("- ", start_here), "")

    # Section 1: Connectivity & Design
    sec <- c(
      sec,
      "## 1. Rating Design and Multi-Facet Graph Connectivity",
      sprintf("- **Total complete ratings**: %d across %d persons (%s).", conn$n_obs, conn$n_person, .tidymfrm_md_code(sp$person)),
      sprintf("- **Non-person facets**: %s (designated rater facet: %s).",
              paste(vapply(sp$facets, .tidymfrm_md_code, character(1)), collapse = ", "), .tidymfrm_md_code(sp$rater_facet)),
      sprintf("- **Rubric category range**: %s to %s (%s).",
              rmin, rmax,
              if (isTRUE(conn$interior_categories_supported)) "all interior categories observed" else "WARNING: empty interior category detected"),
      sprintf("- **Connectivity across all facets**: **%s** (`n_subsets = %d`).",
              if (isTRUE(conn$connected)) "Multi-facet graph connected" else "DISCONNECTED SUBSETS",
              conn$n_subsets)
    )
    if (!isTRUE(conn$connected)) {
      sec <- c(
        sec, "",
        "> Check the links and any external anchors before comparing locations across disconnected subsets."
      )
    }
    sec <- c(sec, "")

    # Section 2: Measurement Model
    if (!is.null(x$fit)) {
      f <- x$fit
      n_ext <- sum(f$person$ExtremeFlag != 0L)
      sec <- c(
        sec,
        "## 2. Many-Facet Measurement",
        sprintf("- **Model and Estimator**: `%s` estimated via `%s` (primary person measure: `%s`; converged = `%s` in %d iterations; `logLik = %.2f`).",
                model_label, f$method, .mfrm_person_scoring_label(f), f$converged, f$iterations, f$loglik),
        if (length(scale_note)) paste("- **Scale identification**:", paste(scale_note, collapse = " ")),
        sprintf("- **Extreme person scores**: %d/%d persons at minimum/maximum possible score.", n_ext, f$n_person)
      )
      if (identical(f$method, "MML") && isTRUE(is.finite(f$population$sigma))) {
        rel <- .mfrm_eap_reliability(f)
        sec <- c(sec, sprintf("- **Latent person distribution**: Population SD = %.3f logits. %s",
                  f$population$sigma, if (is.finite(rel))
                    sprintf("Marginal latent EAP reliability = %.4f.", rel) else
                    "EAP reliability unavailable. It requires verified posterior precision for all free person scores and at least two such scores."))
      }
      sec <- c(sec, "",
               if (length(methods_spec)) c("### Model Specification and Scale Identification (Methods Draft)", "", methods_spec, ""),
               "### Non-Person Facet Parameter Summary", "")
      f_cols <- c("Facet", "Level", "RatingRows", "ObsAvg", "FairM", "Estimate", "ModelSE", "RealSE", "DiagnosticWeight", "DiagnosticObsAvg",
                  "FitBasis", "InfitMnSq", "OutfitMnSq")
      f_disp <- f$facets[, f_cols, drop = FALSE]
      sec <- c(sec, .tidymfrm_fmt_df_md(f_disp, digits = digits), "")

      sec <- c(sec, "### Andrich Step Thresholds", "")
      s_disp <- f$steps[, c("ScaleLevel", "Step", "FromCategory", "ToCategory", "Estimate", "ModelSE"), drop = FALSE]
      sec <- c(sec, .tidymfrm_fmt_df_md(s_disp, digits = digits), "")

      if (!is.null(f$explanatory) && nrow(f$explanatory) > 0L) {
        sec <- c(sec, "### Explanatory Facet Covariates", "", .tidymfrm_fmt_df_md(f$explanatory, digits = digits), "")
      }
      if (!is.null(x$method_comparison)) {
        sec <- c(sec, "### Multi-Estimator Sensitivity Check", "", .tidymfrm_fmt_df_md(x$method_comparison, digits = digits + 1L), "")
      }
      if (!is.null(x$bootstrap)) {
        sec <- c(sec, "### Conditional Parametric Bootstrap Facet Uncertainty", "",
                 .tidymfrm_fmt_df_md(x$bootstrap, digits = digits), "")
      }
    }

    # Section 3: G-Study & D-Study
    if (!is.null(x$gtheory)) {
      gt <- x$gtheory
      gs <- gt$g_study_summary
      sec <- c(
        sec,
        "## 3. Generalizability (G-Study) and Decision (D-Study) Planning",
        sprintf("- **Observed-score generalizability**: Relative `G = %.4f` (`RelSEM = %.3f` rubric points); Absolute dependability `Phi = %.4f` (`AbsSEM = %.3f` rubric points).",
                gs$G, gs$RelSEM, gs$Phi, gs$AbsSEM),
        if (!is.null(gt$design$facet_roles))
          paste("> The G-study uses the weighted score over the specified fixed levels.",
                "Only random facets vary across plans. Absolute error also includes their main effects.",
                "These choices do not change the measurement model.")
        else paste("> Observed-score G and Phi use", gt$method,
                   "for variance estimation. Absolute error also includes facet main effects. These coefficients describe a rating design on the observed scale."),
        "",
        "### Variance Components",
        "",
        .tidymfrm_fmt_df_md(tidy(gt), digits = digits + 1L),
        "",
        if (NROW(plan$table)) c("### D-Study plans at the same rating count", "",
                                .tidymfrm_fmt_df_md(plan$table, digits = digits), ""),
        "### D-Study Candidate Designs",
        "",
        .tidymfrm_fmt_df_md(gt$d_study, digits = digits),
        ""
      )
    }

    # Section 4: Rater Diagnostics, Fair(M), Real SE, Bias, DFF, & Rater Cards
    if (!is.null(x$diagnostics)) {
      sec <- c(
        sec,
        "## 4. Rater Diagnostics, Fair(M), Real SE, and Quality Assurance",
        sprintf(paste("A fit flag requires %s `Infit MnSq` outside `%s`",
          "and `|Infit ZSTD| >= %s`. Missing MnSq prevents screening. Missing ZSTD leaves an outside-MnSq result unresolved. `RealSE` uses plug-in `InfitMnSq`. `OutfitMnSq` and `OutfitZSTD` are shown separately for outlier inspection (for combined Infit-or-Outfit MnSq screening without ZSTD gating, see `diagnose_mfrm()`). Severity flags use a separate rule (not applicable with five or fewer finite raters)."),
                fm_lbl, .mfrm_screen_band(dg$mnsq_range), .mfrm_screen_number(dg$zstd_limit, 1L)),
        sprintf("- **Unavailable rater screens**: %d.", sum(is.na(rt$ScreenFlagged))),
        "",
        "### Rater Diagnostic Summary",
        if (reviewing) "These estimates are provisional. Use observed counts to check assignments. Defer judgments about individual raters."
        else "If you start with FACETS Table 7, read the measure (`Estimate`), `FairM`, SEs and Infit/Outfit here.",
        ""
      )
      rt_cols <- c("Level", "RatingRows", if ("WeightSum" %in% names(rt)) "WeightSum", "ObsAvg", "DiagnosticWeight", "DiagnosticObsAvg", "FairM", "Estimate", "ModelSE", "RealSE",
                   "FitBasis", .mfrm_fit_metrics, "DiagnosticFlag", "InferenceReason")
      rt_disp <- rt[, rt_cols, drop = FALSE]
      sec <- c(sec, .tidymfrm_fmt_df_md(rt_disp, digits = digits), "")

      if (any(tested)) {
        eligible <- pairs[tested, , drop = FALSE]
        pw_top <- utils::head(eligible[order(-abs(eligible$t)), , drop = FALSE], 10L)
        sec <- c(
          sec,
          sprintf("### Top Pairwise Bias Contrasts (%s)", if (identical(dg$bias$df_method, "facets"))
            "RajuSA-Welch, FACETS df convention" else dg$bias$test_label),
          "These contrasts compare an element across two contexts. Up to ten rows are shown in descending order of absolute t. See the interpretation notes for the adjustment method.",
          "",
          .tidymfrm_fmt_df_md(pw_top[, c("TargetFacet", "TargetLevel", "Context1", "Context2", "Contrast", "ContrastSE", "t", "df", "pValue", "pAdj")], digits = digits),
          ""
        )
      }

      if (!is.null(dg$decisions) && nrow(dg$decisions) > 0L) {
        sec <- c(
          sec,
          "### Cut-Score Classification Sensitivity (`ModelSE` vs `RealSE`)",
          "TotalPersons and PendingCount refer to the fitted cohort. ExpectedPersons describes the planned roster. ExpectedOnlyPersons have no retained ratings and UnexpectedPersons are rated outside that roster. DecisionEligible (aliased as PassAvailable) counts persons eligible for pass/fail classification, including verified extreme totals at interior cutoffs via monotone dominance (subject to min_obs_for_decision, default 2). FiniteMeasureCount counts finite logit measures. ExtremeResolved counts unanchored JML extreme totals resolved by monotone dominance; ExtremeExcluded counts extremes left pending. Check score support, the minimum rating count and whether the cutoff lies strictly inside the attainable range. Use the denominator for each cutoff. Borderline counts use conditional MML posterior probability on the passing side (EAP) or signed profile likelihood ratio / discrete one-sided boundary tail probability (WLE/CML/JML) as recorded in ProbabilityBasis, with misfit-inflated Real scale; EAP_WLE_Discordant counts disagreements among EAP_WLE_Compared persons. ExtremeShrinkageReversal compares EAP with the attainable endpoint. CutLogit is unavailable if no cutoff can be inverted or if individual thresholds differ. CutLogitMin and CutLogitMax give the range of available thresholds.",
          "",
          .tidymfrm_fmt_df_md(dg$decisions, digits = digits),
          ""
        )
      }

      if (NROW(unexpected)) {
        sec <- c(
          sec,
          sprintf("### Top Unexpected Ratings (`|StdResidual| >= 2.0`, up to %d rows)", max_unexpected),
          if ("InputRow" %in% names(unexpected)) "For a FACETS Table 4-style review, use `InputRow` to look up the record in the supplied data frame, counting from 1.",
          "",
          .tidymfrm_fmt_df_md(unexpected, digits = digits),
          ""
        )
      }

      sec <- c(
        sec,
        if (reviewing) "> Resolve the calibration issue before using these screens to recommend training or a second rating."
        else "> Use these screens to select rating records for review. Check the rubric, scoring rationales and performance samples before recommending training or a second rating.",
        ""
      )

      if (isTRUE(include_rater_cards) && nrow(rt) > 0L) {
        sec <- c(sec, "## 5. Individual Rater Calibration Feedback Cards", "")
        sec <- add_cards(sec)
      }
    }

    if (any(lengths(details) > 0L)) {
      sec <- c(sec, "## Additional Diagnostic Tables", "")
      for (heading in names(details)) {
        table <- details[[heading]]
        if (NROW(table)) sec <- c(sec, paste0("### ", heading), "", .tidymfrm_fmt_df_md(table, digits = digits), "")
      }
    }
    if (length(report_figs)) sec <- add_figures(c(sec, "## Figures", ""))
    if (length(interpretation)) sec <- c(sec, "## Interpretation notes", "", paste0("- ", interpretation), "")
    md_out <- paste(sec, collapse = "\n")
  } else {
    apa_sec <- c(
      paste0("# ", title), "",
      "## Executive Summary", "",
      paste0("- ", start_here), "",
      "## Method", ""
    )
    if (length(methods_spec)) {
      apa_sec <- c(apa_sec, "### Model Specification and Scale Identification", "", methods_spec, "")
    }
    apa_sec <- c(apa_sec, apa_ref_note, "")
    if (length(scale_note)) apa_sec <- c(apa_sec, paste0("- ", scale_note), "")
    apa_sec <- c(apa_sec, "## Results", "")
    tbl_n <- 0L
    supp_n <- 0L
    add_apa_md_tbl <- function(tbl_title, df, note = NULL, prefix = "Table ",
                               rename_cols = TRUE, rename_estimate = TRUE) {
      if (is.null(df) || !NROW(df)) return(invisible(NULL))
      if (identical(prefix, "Table ")) {
        tbl_n <<- tbl_n + 1L
        lbl <- sprintf("Table %d", tbl_n)
      } else {
        supp_n <<- supp_n + 1L
        lbl <- sprintf("Table S%d", supp_n)
      }
      disp_df <- if (isTRUE(rename_cols)) .mfrm_apa_rename_cols(digits, df, rename_estimate = rename_estimate) else df
      apa_sec <<- c(
        apa_sec,
        sprintf("**%s**", lbl), "",
        sprintf("*%s*", tbl_title), "",
        .tidymfrm_fmt_df_md(disp_df, digits = digits), ""
      )
      if (length(note) && nzchar(note)) apa_sec <<- c(apa_sec, sprintf("*Note.* %s", note), "")
    }
    if (!is.null(x$fit)) {
      f_cols <- c("Facet", "Level", "RatingRows", "ObsAvg", "FairM", "Estimate", "ModelSE", "RealSE", "DiagnosticWeight", "DiagnosticObsAvg",
                  "FitBasis", "InfitMnSq", "OutfitMnSq")
      add_apa_md_tbl("Facet Parameter Estimates", x$fit$facets[, intersect(f_cols, names(x$fit$facets)), drop = FALSE],
                     "Estimates are in logits; ModelSE and RealSE reflect conditional standard errors.")
      s_cols <- c("ScaleLevel", "Step", "FromCategory", "ToCategory", "Estimate", "ModelSE")
      add_apa_md_tbl("Category Threshold Estimates", x$fit$steps[, intersect(s_cols, names(x$fit$steps)), drop = FALSE])
      if (!is.null(x$fit$explanatory) && nrow(x$fit$explanatory) > 0L) {
        add_apa_md_tbl("Explanatory Facet Covariates", x$fit$explanatory)
      }
      if (!is.null(x$method_comparison)) {
        add_apa_md_tbl("Multi-Estimator Sensitivity Check", x$method_comparison)
      }
      if (!is.null(x$bootstrap)) {
        add_apa_md_tbl("Conditional Parametric Bootstrap Facet Uncertainty", x$bootstrap)
      }
    }
    if (!is.null(x$gtheory)) {
      add_apa_md_tbl("Generalizability Study Variance Components", tidy(x$gtheory), rename_estimate = FALSE)
      if (NROW(plan$table)) {
        add_apa_md_tbl("D-Study Plans at the Same Rating Count", plan$table, rename_estimate = FALSE)
      }
      add_apa_md_tbl("Decision Study Candidate Designs", x$gtheory$d_study, rename_estimate = FALSE)
    }
    if (!is.null(x$diagnostics)) {
      rt_cols <- c("Level", "RatingRows", if ("WeightSum" %in% names(rt)) "WeightSum", "ObsAvg", "DiagnosticWeight", "DiagnosticObsAvg",
                   "FairM", "Estimate", "ModelSE", "RealSE", "FitBasis", .mfrm_fit_metrics, "DiagnosticFlag")
      add_apa_md_tbl("Rater Diagnostic Audit", rt[, intersect(rt_cols, names(rt)), drop = FALSE],
                     sprintf("RealSE uses plug-in InfitMnSq. Unavailable rater screens: %d. DiagnosticFlag screens Infit MnSq + |Infit ZSTD| (for combined Infit-or-Outfit MnSq screening without ZSTD gating, see diagnose_mfrm()). p-values are formatted without leading zeros (< .001 when smaller than .001).",
                             sum(is.na(rt$ScreenFlagged))))
      if (any(tested)) {
        eligible <- pairs[tested, , drop = FALSE]
        pw_top <- utils::head(eligible[order(-abs(eligible$t)), , drop = FALSE], 10L)
        add_apa_md_tbl(
          sprintf("Top Pairwise Bias Contrasts (%s)", if (identical(dg$bias$df_method, "facets"))
            "RajuSA-Welch, FACETS df convention" else dg$bias$test_label),
          pw_top[, c("TargetFacet", "TargetLevel", "Context1", "Context2", "Contrast", "ContrastSE", "t", "df", "pValue", "pAdj")]
        )
      }
      if (NROW(dg$decisions)) add_apa_md_tbl("Cut-Score Classification Sensitivity", dg$decisions)
    }
    core_headings <- Filter(.mfrm_apa_is_core_detail, names(details))
    supp_headings <- setdiff(names(details), core_headings)
    for (heading in core_headings) {
      add_apa_md_tbl(heading, details[[heading]], rename_estimate = .mfrm_apa_is_logit_detail(heading))
    }
    if (length(report_figs)) apa_sec <- add_figures(apa_sec)
    supp_nonempty <- Filter(function(h) NROW(details[[h]]) > 0L, supp_headings)
    if (length(supp_nonempty) || (NROW(unexpected) && max_unexpected > 0L)) {
      apa_sec <- c(apa_sec, "## Appendix: Supplementary Audit Tables", "")
      for (heading in supp_nonempty) {
        add_apa_md_tbl(heading, details[[heading]], prefix = "Table S", rename_estimate = FALSE)
      }
      if (NROW(unexpected) && max_unexpected > 0L) {
        add_apa_md_tbl("Unexpected Ratings to Review", unexpected,
                       note = if ("InputRow" %in% names(unexpected)) "InputRow is the one-based row number in the supplied data frame.",
                       prefix = "Table S", rename_cols = FALSE)
      }
    }
    if (isTRUE(include_rater_cards) && !is.null(x$diagnostics) && nrow(rt) > 0L) {
      apa_sec <- c(apa_sec, "## Appendix: Individual Rater Calibration Feedback Cards", "")
      apa_sec <- add_cards(apa_sec)
    }
    if (length(interpretation)) {
      apa_sec <- c(apa_sec, "## Methodological Notes and Caveats", "", paste0("- ", interpretation), "")
    }
    md_out <- paste(apa_sec, collapse = "\n")
  }
  final_out <- if (format == "html") .tidymfrm_md_to_html(md_out, title = title, style = style) else
    .tidymfrm_escape_markdown_html(md_out)

  if (!is.null(file)) {
    con <- file(file, open = "wb", encoding = "UTF-8")
    on.exit(close(con), add = TRUE)
    writeLines(enc2utf8(final_out), con = con, useBytes = TRUE)
    attr(final_out, "file") <- file
    return(invisible(final_out))
  }
  final_out
}
