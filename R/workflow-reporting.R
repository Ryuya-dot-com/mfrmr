# ==============================================================================
# Measurement reports and individual rater feedback
# Optional `flextable`, `kableExtra`, and `officer` exporters in `Suggests`
# ==============================================================================

# Format tested probabilities before rounding, and leave other statistics
# (including real zeros and predicted probabilities) on their own scales.
.mfrm_report_probabilities <- function(d, digits) {
  places <- max(3L, digits)
  for (nm in intersect(names(d), c("pValue", "pAdj", "p.value"))) {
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

.tidymfrm_fmt_df_md <- function(df, digits = 3L) {
  if (is.null(df) || nrow(df) == 0L) return("No rows to display.")
  d <- as.data.frame(df, stringsAsFactors = FALSE)
  d <- .mfrm_report_probabilities(d, digits)
  fmt_col <- function(v) {
    if (is.logical(v)) return(ifelse(is.na(v), "NA", ifelse(v, "Yes", "No")))
    if (is.integer(v)) return(ifelse(is.na(v), "NA", as.character(v)))
    if (is.numeric(v)) {
      return(ifelse(
        is.na(v), "NA",
        ifelse(!is.finite(v), as.character(v), sprintf(paste0("%.", digits, "f"), v))
      ))
    }
    as.character(ifelse(is.na(v), "NA", v))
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

.tidymfrm_md_to_html <- function(md_text, title) {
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
    gsub("\\*\\*([^*]+)\\*\\*", "<strong>\\1</strong>", .tidymfrm_escape_html(t), perl = TRUE)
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

  css <- paste(
    "body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;max-width:960px;margin:2rem auto;padding:0 1.2rem;color:#1e293b;line-height:1.55;background:#ffffff;}",
    "h1,h2,h3{color:#0f172a;margin-top:1.6rem;}",
    "h1{border-bottom:2px solid #cbd5e1;padding-bottom:0.4rem;}",
    "h2{border-bottom:1px solid #e2e8f0;padding-bottom:0.25rem;}",
    "table{border-collapse:collapse;width:100%;margin:1rem 0;font-size:0.92rem;}",
    "th,td{border:1px solid #cbd5e1;padding:0.42rem 0.6rem;text-align:left;overflow-wrap:anywhere;}",
    "th{background:#f8fafc;font-weight:600;}",
    "code{background:#f1f5f9;padding:0.1rem 0.3rem;border-radius:3px;font-size:0.88em;}",
    "blockquote{border-left:4px solid #0072B2;background:#f8fafc;margin:1rem 0;padding:0.6rem 1rem;color:#334155;}",
    sep = "\n"
  )

  paste0(
    "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n<title>",
    .tidymfrm_escape_html(title),
    "</title>\n<style>\n", css, "\n</style>\n</head>\n<body>\n",
    paste(out, collapse = "\n"),
    "\n</body>\n</html>\n"
  )
}

.mfrm_fit_statistics_table <- function(fit, basis = "auto") {
  fm <- .mfrm_resolve_fit_method(fit$facets, fit$method, basis)
  fc <- .mfrm_on_fit_basis(.mfrm_checked_facets(fit), fm)
  cols <- c("Facet", "Level", "ObsCount", "ObsAvg", "FairM", "Estimate",
            "FitBasis", .mfrm_fit_metrics)
  fc[, intersect(cols, names(fc)), drop = FALSE]
}

#' Format Measurement Model, Diagnostic, Planning, and Workflow Tables
#'
#' Format a fitted model, a named list of fitted models, diagnostics, bias/DFF
#' screens, G/D-studies, a tidy workflow, or a result table.
#' @param x A fitted `mfrm_fit`, named list of fitted models, `mfrm_diagnostics`,
#'   `mfrm_bias`, `mfrm_dff`, `mfrm_gtheory`, `mfrm_drift`, `tidymfrm` workflow,
#'   or `data.frame`.
#' @param component For one fit, `facets` (default), `raters`, `persons`, `steps`,
#'   `slopes`, `population` (latent regression coefficients and SD), `explanatory`,
#'   `interactions`, `fit` (element Infit/Outfit statistics), `measures`,
#'   `reliability` (diagnostic separation/homogeneity summary), `unexpected`, or
#'   `glance`. For `mfrm_diagnostics`, defaults to `reliability` (also `measures` /
#'   `fit`, `unexpected`, `steps`, `slopes`). For `mfrm_bias`, defaults to `bias`
#'   (also `pairwise`, `glance`). For `mfrm_dff`, defaults to `dff`. For a named
#'   list of fits, defaults to `comparison`. Workflows default to `raters`.
#' @param engine Markdown, plain data frame, HTML via kableExtra, or Office via flextable.
#' @param digits Number of decimal places. Test probabilities use at least three
#'   places. Values below 0.001 are displayed as less than .001.
#' @param se_type Fitted parameter tables use model SE by default. Real SE applies
#'   to facets and persons. Sandwich SE applies to MML structural parameters.
#' @param level Interval level for fitted parameter tables (default `0.95`).
#'   `conf.level` is accepted as a deprecated alias.
#' @param conf.level Deprecated alias for `level`.
#' @param nested Request a nested likelihood-ratio test in a multi-model comparison.
#' @return A Markdown string, data frame (with optional \code{"caption"} attribute),
#'   kableExtra object, or flextable object.
#' @details Estimates and intervals retain the fitted scale and sign. Slope intervals
#'   use log slopes and return to the ratio scale. EAP model intervals use posterior SD
#'   conditional on calibration. Real-SE intervals are descriptive. Fixed parameters,
#'   unsupported steps, missing intervals and withheld estimates have distinct statuses.
#'   Named model columns show estimate (SE) [lower, upper]. Parameter tables require
#'   matching observations and compatible coding and identification. Shared steps and
#'   facet-specific steps occupy separate rows. Comparison statistics and test eligibility
#'   follow [compare_mfrm()]. A parameter missing from a model is labelled explicitly.
#' @examples
#' # Saved JML calibration of example_core; see fit_mfrm() for estimation.
#' saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
#' ratings <- load_mfrmr_data(saved$dataset)
#' wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                     fit = saved$fit) |>
#'   step_mfrm_diagnose()
#' cat(format_mfrm_table(wf, component = "raters", engine = "markdown"))
#' cat(format_mfrm_table(saved$fit, component = "steps"))
#' cat(format_mfrm_table(diagnose_mfrm(saved$fit)))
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
    component <- if (models) "comparison" else
      if (inherits(x, "mfrm_fit")) "facets" else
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
    rng <- x$mnsq_range %||% c(0.70, 1.30)
    counts <- .mfrm_residual_counts(x)
    caption <- sprintf("Diagnostics: %s (%s) | Active fit basis: %s %s | %s",
                       x$fit$model, x$fit$method, x$fit_method %||% "plugin", .mfrm_screen_band(rng),
                       .mfrm_residual_summary(counts$unexpected, counts$evaluated, counts$unavailable))
    df <- switch(component,
      reliability = .mfrm_screen_table(x$reliability, .mfrm_readiness(x$fit), c("HomogeneityChiSq", "pValue")),
      fit = , measures = .mfrm_fit_display(x$measures, x$fit_method %||% "plugin"),
      unexpected = x$unexpected,
      steps = x$steps,
      slopes = x$slopes,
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
    caption <- paste(c(sprintf("DFF screening (%s | %s: %s vs %s)", x$method, x$group, x$reference, x$focal),
                       x$sign_note, .mfrm_dff_counts(screened$overview)), collapse = " | ")
    df <- switch(component,
      dff = screened$table,
      glance = screened$overview,
      stop("Select dff or glance for `mfrm_dff`.", call. = FALSE)
    )
  } else if (inherits(x, "mfrm_fair_average")) {
    caption <- "Fair Average scores"
    df <- x$reference_scores %||% x$stacked
  } else if (inherits(x, "mfrm_comparison")) {
    s_cmp <- summary(x)
    caption <- s_cmp$comparison_note
    df <- if (component == "comparison") s_cmp$table else if (!is.null(s_cmp$lrt)) s_cmp$lrt else s_cmp$table
  } else if (inherits(x, "mfrm_multivariate_d_study")) {
    df <- x$coefficients
  } else if (inherits(x, "mfrm_multivariate_d_comparison")) {
    df <- x$comparisons
  } else if (inherits(x, "mfrm_plan_comparison")) {
    caption <- "Observed-score D-Study and latent-scale precision comparison"
    df <- x$comparison
  } else if (inherits(x, "mfrm_drift")) {
    df <- as.data.frame(x, component = if (component == "glance") "summary" else "severity")
  } else if (inherits(x, "tidymfrm")) {
    x <- .tidymfrm_refresh(x)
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
        screen <- .mfrm_dff_summary(dg$dff, dg$dff_eligibility, dg$dff_settings)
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

  ds <- gt$d_study
  budgets <- numeric()
  notes <- paste("Use G to compare relative standing and Phi for decisions",
                 "against a fixed standard on the observed rubric scale.")
  if (length(gt$nesting)) {
    nested_counts <- paste(names(gt$nesting), "per", gt$nesting)
    notes <- c(notes, paste0("Read nested counts as ", paste(nested_counts, collapse = ", "), "."))
  }
  for (metric in c("Phi", "G")) {
    target <- gt$targets[[metric]]
    n_available <- sum(is.finite(ds[[metric]]))
    chosen <- gt[[paste0("recommended_for_", tolower(metric))]]
    if (!n_available) {
      why <- paste(unique(ds[[paste0(metric, "Status")]]), collapse = ", ")
      note <- sprintf("All %d candidate plans have unavailable %s (%s). Attainment of the %.2f target cannot be assessed.",
                      nrow(ds), metric, why, target)
    } else if (!nrow(chosen)) {
      note <- sprintf("None of the %d evaluable plans reaches %s = %.2f (%d plans unavailable).",
                      n_available, metric, target, nrow(ds) - n_available)
    } else {
      allocation <- paste(paste(gt$facets, unlist(chosen[1L, gt$facets], use.names = FALSE)), collapse = " x ")
      budgets <- c(budgets, chosen$TotalRatingsPerPerson[1L])
      note <- sprintf(paste("For the %s target of %.2f, the lowest rating count among",
        "evaluable plans that reach the target is %.0f per person (%s, projected %s = %.*f)."),
        metric, target, chosen$TotalRatingsPerPerson[1L], allocation, metric, digits, chosen[[metric]][1L])
    }
    notes <- c(notes, note)
  }
  equal_count <- ds[ds$TotalRatingsPerPerson %in% budgets,
    c(gt$facets, "TotalRatingsPerPerson", "G", "Phi", "MeetsTargetG", "MeetsTargetPhi"), drop = FALSE]
  equal_count <- equal_count[order(equal_count$TotalRatingsPerPerson), , drop = FALSE]
  if (length(budgets)) notes <- c(notes, paste("These are point projections for the evaluated",
    "designs. Check staffing costs and the availability of comparable raters or criteria."))
  list(notes = notes, table = equal_count)
}

.mfrm_build_pseudonym_map <- function(ids, prefix) {
  vals <- as.character(ids)
  vals <- vals[!is.na(vals) & nzchar(trimws(vals))]
  u <- .mfrm_sort_radix(unique(vals))
  if (!length(u)) return(stats::setNames(character(0), character(0)))
  width <- max(2L, nchar(length(u)))
  stats::setNames(sprintf("%s_%0*d", prefix, width, seq_along(u)), u)
}

.mfrm_map_ids <- function(x, map) {
  if (!length(map) || !length(x)) return(x)
  ch <- as.character(x)
  idx <- match(ch, names(map))
  hit <- !is.na(idx)
  if (!any(hit)) return(x)
  ch[hit] <- unname(map[idx[hit]])
  if (is.factor(x)) factor(ch, levels = unique(c(unname(map[match(levels(x), names(map))]), ch[!is.na(ch)]))) else ch
}

.mfrm_replace_ids_in_text <- function(text, map, prose = FALSE, prefixes = character(0)) {
  if (!length(map) || !length(text)) return(text)
  keys <- names(map)
  ord <- order(-nchar(keys), keys)
  keys <- keys[ord]
  vals <- unname(map[ord])
  out <- as.character(text)
  pref_clean <- unique(as.character(c("Person", "Rater", "Level", prefixes)))
  pref_clean <- pref_clean[!is.na(pref_clean) & nzchar(pref_clean)]
  pref_esc <- gsub("([][{}()+*^$.|\\\\?])", "\\\\\\1", pref_clean)
  pref_alt <- paste(pref_esc, collapse = "|")
  # Two-pass simultaneous replacement prevents chaining/swapping when original
  # IDs resemble pseudonyms (e.g., "Rater_01").
  tok_prefix <- "\u001eMFRMR_ANON_"
  tok_suffix <- "\u001f"
  while (any(grepl(tok_prefix, out, fixed = TRUE))) {
    tok_prefix <- paste0(tok_prefix, "_")
  }
  tokens <- paste0(tok_prefix, seq_along(keys), tok_suffix)
  for (i in seq_along(keys)) {
    k <- keys[i]
    if (!nzchar(k)) next
    esc <- gsub("([][{}()+*^$.|\\\\?])", "\\\\\\1", k)
    tok <- tokens[i]
    is_non_ascii <- grepl("[^\\x00-\\x7F]", k, perl = TRUE)
    is_short_or_num <- !is_non_ascii && (nchar(k) < 3L || grepl("^[0-9]+$", k))
    if (isTRUE(prose) && is_short_or_num) {
      out <- gsub(paste0("(`", esc, "`)"), paste0("`", tok, "`"), out, perl = TRUE)
      out <- gsub(paste0("('", esc, "')"), paste0("'", tok, "'"), out, perl = TRUE)
      out <- gsub(paste0("(\"", esc, "\")"), paste0("\"", tok, "\""), out, perl = TRUE)
      if (nzchar(pref_alt)) {
        out <- gsub(paste0("(?i)((?:", pref_alt, ")[\\s:=]+)", esc, "(?![A-Za-z0-9_])"),
                    paste0("\\1", tok), out, perl = TRUE)
      }
      out <- gsub(paste0("(?<![A-Za-z0-9_])", esc, "(?=\\s*[-\u2212]\\s*)"),
                  tok, out, perl = TRUE)
      out <- gsub(paste0("(?<=\\s[-\u2212]\\s)", esc, "(?![A-Za-z0-9_])"),
                  tok, out, perl = TRUE)
    } else if (is_non_ascii || grepl("^[[:alnum:]_].*[[:alnum:]_]$|^[[:alnum:]_]$", k)) {
      pat <- paste0("(*UCP)(?<![[:alnum:]_])", esc, "(?![[:alnum:]_])")
      out <- gsub(pat, tok, out, perl = TRUE)
    } else {
      out <- gsub(esc, tok, out, perl = TRUE)
    }
  }
  for (i in seq_along(keys)) {
    if (!nzchar(keys[i])) next
    out <- gsub(tokens[i], vals[i], out, fixed = TRUE)
  }
  out
}

.mfrm_collect_report_id_maps <- function(x) {
  sp <- x$spec
  p_col <- sp$person
  r_col <- sp$rater_facet
  p_ids <- c(
    if (is.data.frame(x$data) && p_col %in% names(x$data)) as.character(x$data[[p_col]]),
    if (!is.null(x$fit$person)) as.character(x$fit$person$Person),
    if (!is.null(x$fit$encoding$person_levels)) as.character(x$fit$encoding$person_levels),
    if (!is.null(x$connectivity$rater_linkage$bridge_persons)) as.character(x$connectivity$rater_linkage$bridge_persons),
    if (!is.null(x[["drift"]]$person_table)) as.character(x[["drift"]]$person_table$Person)
  )
  r_ids <- c(
    if (is.data.frame(x$data) && r_col %in% names(x$data)) as.character(x$data[[r_col]]),
    if (!is.null(x$fit$facets)) as.character(x$fit$facets$Level[x$fit$facets$Facet == r_col]),
    if (!is.null(x$fit$encoding$facet_levels[[r_col]])) as.character(x$fit$encoding$facet_levels[[r_col]]),
    if (!is.null(x$diagnostics$raters)) as.character(x$diagnostics$raters$Level),
    if (!is.null(x[["drift"]]$rater_drift_table)) as.character(x[["drift"]]$rater_drift_table$Rater)
  )
  list(
    person = .mfrm_build_pseudonym_map(p_ids, "Person"),
    rater = .mfrm_build_pseudonym_map(r_ids, "Rater"),
    person_col = p_col,
    rater_col = r_col
  )
}

.mfrm_anon_list_field <- function(x, map, sep = ", ") {
  if (!length(map) || !length(x)) return(x)
  vapply(as.character(x), function(s) {
    if (is.na(s) || !nzchar(s)) return(s)
    parts <- trimws(strsplit(s, sep, fixed = TRUE)[[1L]])
    paste(.mfrm_map_ids(parts, map), collapse = sep)
  }, character(1), USE.NAMES = FALSE)
}

.mfrm_anon_table <- function(df, maps, heading = "") {
  if (!is.data.frame(df) || !ncol(df)) return(df)
  p_map <- maps$person
  r_map <- maps$rater
  p_col <- maps$person_col
  r_col <- maps$rater_col
  nms <- names(df)
  is_rater_heading <- grepl(
    "Rater|DFF|Observed Score Range|Observed Rating Counts|Panel effective resistance|Rating network robustness",
    heading, ignore.case = TRUE
  )
  is_contrast_heading <- grepl(
    "Contrast|Population sensitivity|Facet exposure|Direct overlap",
    heading, ignore.case = TRUE
  )
  is_rater_contrast_table <- isTRUE(maps$contrast_is_rater) && grepl(
    "Contrast weights|Facet exposure|Direct overlap|Contrast influence",
    heading, ignore.case = TRUE
  )
  if ("Facet" %in% nms && "Level" %in% nms) {
    f_vals <- as.character(df$Facet)
    lv <- as.character(df$Level)
    p_rows <- f_vals %in% c("Person", p_col)
    r_rows <- f_vals == r_col
    if (any(p_rows)) lv[p_rows] <- .mfrm_map_ids(lv[p_rows], p_map)
    if (any(r_rows)) lv[r_rows] <- .mfrm_map_ids(lv[r_rows], r_map)
    df$Level <- lv
  }
  if ("Group" %in% nms && "Level" %in% nms) {
    g_vals <- as.character(df$Group)
    lv <- as.character(df$Level)
    r_rows <- g_vals == r_col
    p_rows <- g_vals %in% c("Person", p_col)
    if (any(r_rows)) lv[r_rows] <- .mfrm_map_ids(lv[r_rows], r_map)
    if (any(p_rows)) lv[p_rows] <- .mfrm_map_ids(lv[p_rows], p_map)
    df$Level <- lv
  }
  if ("FacetA" %in% nms && "LevelA" %in% nms) {
    r_rows <- as.character(df$FacetA) == r_col
    if (any(r_rows)) df$LevelA[r_rows] <- .mfrm_map_ids(df$LevelA[r_rows], r_map)
  }
  if ("FacetB" %in% nms && "LevelB" %in% nms) {
    r_rows <- as.character(df$FacetB) == r_col
    if (any(r_rows)) df$LevelB[r_rows] <- .mfrm_map_ids(df$LevelB[r_rows], r_map)
  }
  if ("TargetFacet" %in% nms && "TargetLevel" %in% nms) {
    r_rows <- as.character(df$TargetFacet) == r_col
    if (any(r_rows)) df$TargetLevel[r_rows] <- .mfrm_map_ids(df$TargetLevel[r_rows], r_map)
  }
  if ("ContextFacet" %in% nms) {
    r_ctx <- as.character(df$ContextFacet) == r_col
    for (cn in intersect(c("Context1", "Context2", "ContextLevel"), nms)) {
      if (any(r_ctx)) df[[cn]][r_ctx] <- .mfrm_map_ids(df[[cn]][r_ctx], r_map)
    }
  } else if (grepl("Pairwise Bias", heading, ignore.case = TRUE) && "TargetFacet" %in% nms) {
    for (cn in intersect(c("Context1", "Context2"), nms)) {
      df[[cn]] <- .mfrm_map_ids(df[[cn]], r_map)
    }
  }
  for (cn in intersect(c(p_col, "Person"), nms)) {
    if (is.character(df[[cn]]) || is.factor(df[[cn]])) df[[cn]] <- .mfrm_map_ids(df[[cn]], p_map)
  }
  for (cn in intersect(c(r_col, "Rater", "MirrorLevel"), nms)) {
    if (is.character(df[[cn]]) || is.factor(df[[cn]])) df[[cn]] <- .mfrm_map_ids(df[[cn]], r_map)
  }
  if ("Level" %in% nms && (is_rater_heading || is_rater_contrast_table) && !any(c("Facet", "Group") %in% nms)) {
    df$Level <- .mfrm_map_ids(df$Level, r_map)
  }
  if ("Levels" %in% nms && is_rater_contrast_table) df$Levels <- .mfrm_anon_list_field(df$Levels, r_map)
  if ("BridgePersons" %in% nms) df$BridgePersons <- .mfrm_anon_list_field(df$BridgePersons, p_map)
  if ("Raters" %in% nms && is.character(df$Raters)) df$Raters <- .mfrm_anon_list_field(df$Raters, r_map)
  if ("Panel" %in% nms && is.character(df$Panel)) df$Panel <- .mfrm_anon_list_field(df$Panel, r_map)
  if (is_contrast_heading) {
    for (cn in intersect(c("Contrast", "OtherContrast", "Comparison", "NextCheck", "Interpretation"), nms)) {
      df[[cn]] <- .mfrm_replace_ids_in_text(df[[cn]], r_map)
    }
    if (grepl("covariance", heading, ignore.case = TRUE)) {
      new_nms <- .mfrm_replace_ids_in_text(names(df), r_map)
      names(df) <- new_nms
      if (!is.null(rownames(df))) rownames(df) <- .mfrm_replace_ids_in_text(rownames(df), r_map)
    }
  }
  if (grepl("explanatory", heading, ignore.case = TRUE) && "Facet" %in% nms && "Term" %in% nms) {
    r_ex <- as.character(df$Facet) == r_col
    if (any(r_ex)) df$Term[r_ex] <- .mfrm_replace_ids_in_text(df$Term[r_ex], r_map, prose = FALSE)
    p_ex <- as.character(df$Facet) %in% c("Person", p_col)
    if (any(p_ex)) df$Term[p_ex] <- .mfrm_replace_ids_in_text(df$Term[p_ex], p_map, prose = FALSE)
  }
  if (grepl("comparison", heading, ignore.case = TRUE)) {
    for (cn in nms) {
      if (is.character(df[[cn]]) && cn %in% c("ComparisonNote", "Note", "Raters", "MaxDiffRaters")) {
        df[[cn]] <- .mfrm_replace_ids_in_text(.mfrm_replace_ids_in_text(df[[cn]], p_map, prose = TRUE), r_map, prose = TRUE)
      }
    }
  }
  if (grepl("unexpected", heading, ignore.case = TRUE)) {
    for (cn in intersect(c(p_col, "Person"), nms)) df[[cn]] <- .mfrm_map_ids(df[[cn]], p_map)
    for (cn in intersect(c(r_col, "Rater"), nms)) df[[cn]] <- .mfrm_map_ids(df[[cn]], r_map)
  }
  df
}

.mfrm_anon_prose <- function(lines, maps) {
  if (!length(lines)) return(lines)
  prefixes <- c(maps$person_col, maps$rater_col)
  out <- .mfrm_replace_ids_in_text(lines, maps$person, prose = TRUE, prefixes = prefixes)
  .mfrm_replace_ids_in_text(out, maps$rater, prose = TRUE, prefixes = prefixes)
}


#' Render Measurement Reports and Individual Rater Feedback
#'
#' Generates a structured Markdown, standalone HTML, or Word (`docx`) report
#' synthesizing multi-facet connectivity, Many-Facet Rasch and Generalized Partial
#' Credit Measurement (`RSM`/`PCM`/`GPCM` and optional Markov rater drift),
#' observed-score Generalizability and Decision Studies (`G-Study`/`D-Study`),
#' rater diagnostics (`Fair(M)`, `ModelSE` vs `RealSE`, `Infit`/`Outfit`),
#' optional `RajuSA-Welch` pairwise bias, DFF, and cut-score sensitivity tables,
#' and individual rater calibration feedback cards.
#' For group comparisons, the full report lists primary DFF decisions, group
#' counts and suggested next checks by rater, including exclusions. The opening
#' summary distinguishes fit and severity flags from primary group decisions,
#' and a focused rater card includes the selected rater's DFF decision, evidence
#' and next check.
#' The opening summary highlights withheld pass decisions and limits of
#' rater screening. When calibration requires review, it suggests a first check.
#' The main facet, step and rater tables omit standard errors during review.
#' Feedback cards omit adjusted scores. A standalone card retains the
#' descriptive location if weights alone prompted review. See [mfrmr_messages].
#' Compare equal-count plans in the D-study section. In the unexpected
#' ratings table, `InputRow` is the one-based row of the supplied data frame.
#' Only finite standardized residuals contribute to the unexpected-rating count.
#' During calibration review, these residuals describe the provisional fit.
#' Only tested pairwise contrasts enter the ranking. A separate table counts
#' withheld comparisons by reason. Use `summary(wf)$pairwise_bias` for all rows.
#'
#' Scoring batches report WLE, conditional SE, status, rating row events and a
#' reproducibility manifest. Requested cut points and score sensitivity by omitted level are included.
#' For these reports, supply format, file, title or digits.
#' Workflow reports include the calibration manifest when the fit recorded one.
#'
#' @param x A workflow from [mfrm_analysis()] or [mfrm_workflow()], or a
#'   fixed-calibration scoring batch from [score_mfrm_bundle()].
#' @param format Output format: `"markdown"` (default), `"html"`, or `"docx"`
#'   (requires optional `officer` package in `Suggests`).
#' @param file Optional file path (use `tempfile(tmpdir = tempdir(), ...)` in
#'   examples and tests). Required when `format = "docx"`.
#' @param title Report heading string.
#' @param include_rater_cards Logical; if `TRUE` (default), appends individual
#'   actionable calibration feedback cards for each rater. Omitting the cards
#'   and setting `max_unexpected = 0` still leaves identifiers in rater tables,
#'   linkage notes and supporting observations for contrasts. Review the report
#'   before sharing it.
#' @param max_unexpected Maximum number of unexpected rating rows (`|StdResidual| >= 2`)
#'   to list (default `10L`).
#' @param digits Rounding digits for formatted numeric tables (default `3L`).
#' @param rater Optional ID for a focused rater feedback report.
#' @param tolerance Optional practical tolerance in logits. Supply a nonnegative half-width or a lower and upper limit containing zero.
#' @param facet_contrasts Optional named list of signed contrasts for the assessment report.
#' @param population_alternative Optional second MML fit for a population sensitivity
#'   comparison of `facet_contrasts`. See [mfrm_contrasts()].
#' @param contrast_facet Facet for these contrasts. Defaults to the workflow rater facet.
#' @param response_id Optional performance identifier for direct overlap in [mfrm_contrasts()].
#' @param criterion_facet Optional non-rater facet for within-criterion score
#'   SDs, residual versus expected-score correlations and matched residual
#'   associations. Interpretation depends on the fitted model and assignment.
#' @param reference_plan Optional common rating plan for original-scale person scores.
#' @param fair_level Level of the conditional normal approximation for common-plan scores.
#' @param se_type Optional calibration interval tables using model, real or sandwich SE.
#'   Real SE covers facets. Model and MML sandwich SE also cover steps and slopes.
#'   A focused report shows the requested rater's location interval.
#' @param contrast_se_type Optional covariance basis (`"model"` or `"sandwich"`) for
#'   `facet_contrasts`. Defaults to `"sandwich"` when `se_type = "sandwich"`, and
#'   `"model"` otherwise (including when `se_type = "real"` is selected for individual elements).
#' @param level Confidence level for parameter intervals (default `0.95`).
#'   Supplying a level alone selects model SE. Omit both arguments for the usual report.
#' @param conf.level Deprecated alias for `level`.
#' @param anonymize Logical; default `FALSE`. When `TRUE`, replaces person and
#'   rater identifiers with deterministic pseudonyms (`Person_XX`, `Rater_XX` in
#'   sorted label order) across tables, notes, cards, and contrast labels.
#' @return Character string containing the formatted Markdown/HTML report, or
#'   the output `.docx` file path (invisibly when `file` is supplied).
#' @examples
#' # Saved JML calibration of example_core; see fit_mfrm() for estimation.
#' saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
#' ratings <- load_mfrmr_data(saved$dataset)
#' wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                     fit = saved$fit) |>
#'   step_mfrm_diagnose()
#' md <- render_mfrm_report(wf, format = "markdown")
#' tmp_html <- tempfile(tmpdir = tempdir(), fileext = ".html")
#' render_mfrm_report(wf, format = "html", file = tmp_html)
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
                               population_alternative = NULL, conf.level = NULL, anonymize = FALSE) {
  if (!is.logical(anonymize) || is.object(anonymize) || !is.null(dim(anonymize)) ||
      length(anonymize) != 1L || is.na(anonymize)) {
    stop("`anonymize` must be TRUE or FALSE.", call. = FALSE)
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
        !missing(contrast_se_type) || !missing(tolerance) || !missing(population_alternative))
      stop("Scoring batch reports accept format, file, title, digits and anonymize.", call. = FALSE)
    if (!identical(.mfrm_sha256(x$scores), x$manifest[["scores_sha256"]]))
      stop("Scores differ from the recorded SHA-256.", call. = FALSE)
    if (missing(title)) title <- "Fixed-calibration scoring report"
    cal_note <- if (!identical(x$manifest[["calibration_readiness"]], "ready")) {
      reasons <- x$manifest[["calibration_readiness_reasons"]]
      sprintf(" Calibration readiness is `%s`%s.", x$manifest[["calibration_readiness"]],
              if (!is.na(reasons) && nzchar(reasons)) paste0(" (", reasons, ")") else "")
    } else ""
    note <- sprintf("%s of %s incoming ratings contributed to WLE scoring. SEs condition on calibration %s.%s",
                    x$manifest[["scoring_retained_rows"]], x$manifest[["scoring_input_rows"]],
                    .tidymfrm_md_code(x$manifest[["bundle_version"]]), cal_note)
    tables <- list("Person scores (logits)" = x$scores)
    checks <- x[intersect(c("cut_scores", "leave_one_out", "influence", "influence_summary"), names(x))]
    if (length(checks) || "decision_sha256" %in% names(x$manifest)) {
      if (!identical(.mfrm_sha256(checks), unname(x$manifest["decision_sha256"])))
        stop("Decision results differ from the recorded SHA-256.", call. = FALSE)
      if (!is.null(x$cut_scores))
        note <- c(note, paste0("WLE cuts in logits (use unrounded scores, equality enters the higher category): ",
                              paste(format(x$cut_scores, digits = 15, trim = TRUE), collapse = ", "), "."))
      if (!is.null(x$leave_one_out)) {
        note <- c(note, paste("Omit each level of", .tidymfrm_md_code(x$leave_one_out),
          "in turn, holding calibration fixed. Counts include only affected people. Review changes and unavailable comparisons before acting."))
        tables[["Score sensitivity by omitted level"]] <- x$influence_summary
      }
    }
    tables[["Rating row events"]] <- x$row_events
    tables[["Reproducibility manifest"]] <- .mfrm_manifest_table(x$manifest)
    if (isTRUE(anonymize)) {
      p_map <- .mfrm_build_pseudonym_map(c(x$scores$Person, x$row_events$Person), "Person")
      r_map <- if (!is.null(x$leave_one_out) && !is.null(x$influence_summary)) {
        col_loo <- intersect(c(x$leave_one_out, "Level"), names(x$influence_summary))
        if (length(col_loo)) .mfrm_build_pseudonym_map(x$influence_summary[[col_loo[1L]]], x$leave_one_out) else character(0)
      } else character(0)
      maps <- list(person = p_map, rater = r_map, person_col = "Person", rater_col = x$leave_one_out %||% "Rater")
      tables <- lapply(stats::setNames(names(tables), names(tables)), function(hd) .mfrm_anon_table(tables[[hd]], maps, hd))
      note <- c("Identifiers anonymized: person and facet identifiers are replaced with deterministic pseudonyms in sorted label order; original identifiers are omitted from this report.",
                .mfrm_anon_prose(note, maps))
    }
    return(.mfrm_render_table_report(note, tables, match.arg(format), file, title, digits))
  }
  if (!inherits(x, "tidymfrm")) {
    stop("`x` must be a `tidymfrm` object created by `mfrm_analysis()` or `mfrm_workflow()`.", call. = FALSE)
  }
  if (!is.null(tolerance) && is.null(facet_contrasts)) stop("Supply facet_contrasts with tolerance.", call. = FALSE)
  if (!is.null(population_alternative) && is.null(facet_contrasts))
    stop("Supply facet_contrasts with population_alternative.", call. = FALSE)
  if (!is.null(facet_contrasts) && !is.null(rater))
    stop("Supply facet_contrasts to the assessment report.", call. = FALSE)
  x <- .tidymfrm_refresh(x, separate_dff = !is.null(rater))
  anon_maps <- if (isTRUE(anonymize)) .mfrm_collect_report_id_maps(x) else NULL
  anon_banner <- "Identifiers anonymized: person and rater IDs are replaced with deterministic pseudonyms (Person_XX, Rater_XX) in sorted label order; original identifiers are omitted from this report."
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
  manifest <- .mfrm_manifest_table(x$fit$provenance$manifest)
  if (!is.null(rater)) {
    intervals[["Reproducibility manifest"]] <- manifest
    if (!is.null(reference_plan)) {
      stop("Supply reference_plan to the assessment report. Use the rater card for the fitted rater's Fair(M).", call. = FALSE)
    }
    if (missing(title)) title <- "Individual rater feedback"
    return(.mfrm_render_rater_card(x, rater, criterion_facet, max_unexpected, format, file, title, digits,
                                   intervals, anon_maps = anon_maps))
  }
  conn <- x$connectivity
  sp <- x$spec
  rmin <- if (!is.null(x$fit)) x$fit$rating_min else sp$rating_min %||% min(as.numeric(x$data[[sp$score]]), na.rm = TRUE)
  rmax <- if (!is.null(x$fit)) x$fit$rating_max else sp$rating_max %||% max(as.numeric(x$data[[sp$score]]), na.rm = TRUE)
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
                .mfrm_residual_note(.tidymfrm_obs_col(dg$observations, "UnexpectedFlag")),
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
      if (length(positive)) paste("Higher locations imply more lenient scoring or easier conditions for positively oriented facets:",
                                  paste(positive, collapse = ", ")),
      if (any(x$fit$facets$Sign < 0, na.rm = TRUE))
        "For negative facet signs, higher locations indicate stricter scoring or more difficult conditions.")
  }
  if (!is.null(dg)) {
    rt <- dg$raters
    group <- match(as.character(enc$retained_data[[sp$rater_facet]]), as.character(rt$Level))
    rt$RatingRows <- tabulate(group, nbins = nrow(rt))
    if (!is.null(enc$weight_col)) {
      rt$WeightSum <- as.numeric(rowsum(enc$weight, group)[as.character(seq_len(nrow(rt))), 1L])
      review <- c(review, "RatingRows counts retained rows. WeightSum sums observation weights. ObsCount in fit diagnostics can differ from the number of ratings.")
    }
  }
  score_columns <- c("Level", "SDScore", "ObservedMin", "ObservedMax", "AtMinimum", "AtMaximum", "ScorePattern")
  slope_columns <- c("Facet", "Level", "Estimate", "ModelSE", "SandwichSE", "Formula")
  metadata <- .mfrm_report_metadata(x)
  report_tables <- .mfrm_report_tables(x, reference_plan, fair_level)
  if (!is.null(fit_summary$contrasts)) {
    ct_tables <- .mfrm_contrast_tables(fit_summary$contrasts)
    # Keep the decision beside the reason in rendered reports. The full
    # table remains available in summary(workflow) and spreadsheet exports.
    ct <- ct_tables[["Main facet contrasts"]]
    display <- intersect(c("Facet", "Contrast", "Decision", "Interpretation", "Estimate", "SE",
                           "Lower", "Upper", "ToleranceLower", "ToleranceUpper"), names(ct))
    if ("WithinPersonSupport" %in% names(ct))
      display <- c(display, "SharedPersons", "ComparedPersons")
    context <- c("Contrast", "Status", intersect("WithinPersonSupport", names(ct)), "LinkBasis", "NextCheck")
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
    .mfrm_bias_screen_note(dg[["bias"]]),
    if (length(intervals) && !is.null(fit_summary$contrasts))
      sprintf("Individual parameter intervals use %s; signed facet contrasts use %s covariance.",
              .mfrm_se_label(x$fit, "facets", basis), fit_summary$contrasts$design$CovarianceBasis[1L]),
    if (NROW(report_tables[["Separation, strata, and fixed-effect homogeneity"]]))
      "Homogeneity uses diagonal ModelSE variances. Read its nominal p-value as a screen, particularly for EAP or constrained measures.",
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
  dff <- .mfrm_dff_summary(dg$dff, dg$dff_eligibility, dg$dff_settings)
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
  details <- c(list("Calibration methods" = metadata$calibration), intervals, report_tables, list(
    "GMFRM Discrimination Parameters" = x$fit$slopes[, slope_columns, drop = FALSE],
    "Reproducibility manifest" = manifest,
    "Calibration input row events" = event_counts,
    "Withheld pairwise contrasts" = withheld,
    "DFF rating selection" = dff_counts,
    "DFF comparison" = if (NROW(ov)) ov[c("Method", "Facet", "Group", "Reference", "Focal", "ContrastUnit", "MinObs")],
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
        direction <- if (ct$FacetSign < 0) "stricter" else "more lenient"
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
    review[1L] <- paste("Fit and severity -", review[1L])
    counts <- table(dff$review$Decision)
    group_note <- paste("Primary group comparisons -", paste(names(counts), counts, collapse = ", "))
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
  start_here <- c(cut_note, nb_note, .tidymfrm_review_note(x, readiness),
                  if (isFALSE(readiness$ready))
                    "Use the fitted values for diagnosis only. Defer rater judgments and check each planned comparison separately.",
                  lead, design,
                  if (isTRUE(conn$rater_linkage$n_components > 1L)) linkage,
                  if (!isFALSE(readiness$ready)) calibration, fit_summary$population$fixed_assumption$note,
                  fit_summary$inference_scope, review[1L], group_note,
                  .tidymfrm_small_panel_note(dg),
                  if (!is.null(dg)) review[2L])
  interpretation <- unique(c(calibration, roster_note, linkage, anchors, plan$notes,
                             review[-1L], notes))
  # The calibration scope already includes the JML scoring note.
  interpretation <- setdiff(interpretation, c(start_here, .mfrm_jml_extreme_note(x$fit)))

  # Use the same identifiable locations in Markdown, HTML and Word tables.
  if (!is.null(x$fit)) {
    basis <- dg$fit_method %||% .mfrm_resolve_fit_method(x$fit$facets, x$fit$method)
    x$fit$facets <- .mfrm_fit_display(fit_summary$facets, basis)
  }
  reviewing <- isFALSE(readiness$ready)
  if (reviewing) {
    x$fit$facets[c("ModelSE", "RealSE")] <- NA_real_
    x$fit$steps$ModelSE[] <- NA_real_
    if (!is.null(dg)) rt[c("ModelSE", "RealSE")] <- NA_real_
  }
  if (!is.null(anon_maps)) {
    anon_maps$contrast_is_rater <- !is.null(fit_summary$contrasts) &&
      identical(ct$Facet[1L], sp$rater_facet)
    start_here <- c(anon_banner, .mfrm_anon_prose(start_here, anon_maps))
    interpretation <- .mfrm_anon_prose(interpretation, anon_maps)
    if (length(scale_note)) scale_note <- .mfrm_anon_prose(scale_note, anon_maps)
    if (!is.null(x$fit$facets)) {
      x$fit$facets <- .mfrm_anon_table(x$fit$facets, anon_maps, "Facet Parameter Estimates")
    }
    if (!is.null(x$fit$steps) && identical(x$fit$step_facet, sp$rater_facet) &&
        "ScaleLevel" %in% names(x$fit$steps)) {
      x$fit$steps$ScaleLevel <- .mfrm_map_ids(x$fit$steps$ScaleLevel, anon_maps$rater)
    }
    if (!is.null(x$fit$explanatory) && nrow(x$fit$explanatory) > 0L) {
      x$fit$explanatory <- .mfrm_anon_table(x$fit$explanatory, anon_maps, "Explanatory Facet Covariates")
    }
    if (!is.null(x$method_comparison)) {
      x$method_comparison <- .mfrm_anon_table(x$method_comparison, anon_maps, "Multi-Estimator Sensitivity Check")
    }
    if (!is.null(x$bootstrap)) {
      x$bootstrap <- .mfrm_anon_table(x$bootstrap, anon_maps, "Bootstrap")
    }
    if (!is.null(dg)) {
      rt_obs_ids <- as.character(dg$observations[[sp$rater_facet]])
      rt_raw_levels <- as.character(rt$Level)
      rt <- .mfrm_anon_table(rt, anon_maps, "Rater Diagnostic Audit")
      if (NROW(pairs)) pairs <- .mfrm_anon_table(pairs, anon_maps, "Pairwise Bias")
      if (NROW(unexpected)) unexpected <- .mfrm_anon_table(unexpected, anon_maps, "Unexpected ratings")
    }
    for (hd in names(details)) {
      details[[hd]] <- .mfrm_anon_table(details[[hd]], anon_maps, hd)
    }
  } else {
    rt_obs_ids <- if (!is.null(dg)) as.character(dg$observations[[sp$rater_facet]]) else character(0)
    rt_raw_levels <- if (!is.null(dg)) as.character(rt$Level) else character(0)
  }

  if (identical(format, "docx")) {
    if (!requireNamespace("officer", quietly = TRUE)) {
      stop("Install suggested package 'officer' to export `.docx` reports.", call. = FALSE)
    }
    if (is.null(file) || !nzchar(file)) {
      stop("Supply `file` (e.g., `tempfile(tmpdir = tempdir(), fileext = '.docx')`) when `format = 'docx'`.", call. = FALSE)
    }
    doc <- officer::read_docx()
    doc <- officer::body_add_par(doc, title, style = "heading 1")
    doc <- officer::body_add_par(doc, "Start here", style = "heading 2")
    for (note in start_here) doc <- officer::body_add_par(doc, note, style = "Normal")
    add_table <- .mfrm_docx_writer(digits)
    if (!is.null(x$fit)) {
      doc <- add_table(doc, "Facet Parameter Estimates",
                          x$fit$facets[, c("Facet", "Level", "ObsCount", "FairM", "Estimate", "ModelSE", "RealSE", "FitBasis", "InfitMnSq")])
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
                       rt[, c("Level", "RatingRows", if ("WeightSum" %in% names(rt)) "WeightSum",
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
    if (length(interpretation)) {
      doc <- officer::body_add_par(doc, "Interpretation notes", style = "heading 2")
      for (note in interpretation) doc <- officer::body_add_par(doc, note, style = "Normal")
    }
    print(doc, target = file)
    return(invisible(file))
  }

  sec <- c(paste0("# ", title), "", "## Start here", "", paste0("- ", start_here), "")

  # Section 1: Connectivity & Design
  sec <- c(
    sec,
    "## 1. Rating Design and Multi-Facet Graph Connectivity",
    sprintf("- **Total complete ratings**: %d across %d persons (%s).", conn$n_obs, conn$n_person, .tidymfrm_md_code(sp$person)),
    sprintf("- **Non-person facets**: %s (designated rater facet: %s).",
            paste(vapply(sp$facets, .tidymfrm_md_code, character(1)), collapse = ", "), .tidymfrm_md_code(sp$rater_facet)),
    sprintf("- **Rubric category range**: %.0f to %.0f (%s).",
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
              model_label, f$method, f$score_method, f$converged, f$iterations, f$loglik),
      if (length(scale_note)) paste("- **Scale identification**:", paste(scale_note, collapse = " ")),
      sprintf("- **Extreme person scores**: %d/%d persons at minimum/maximum possible score.", n_ext, f$n_person)
    )
    if (identical(f$method, "MML") && is.finite(f$population$eap_reliability)) {
      sec <- c(
        sec,
        sprintf("- **Latent person distribution**: Population SD = %.3f logits; marginal latent EAP reliability = %.4f.",
                f$population$sigma, f$population$eap_reliability)
      )
    }
    sec <- c(sec, "", "### Non-Person Facet Parameter Summary", "")
    f_cols <- c("Facet", "Level", "ObsCount", "ObsAvg", "FairM", "Estimate", "ModelSE", "RealSE",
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
    fm_lbl <- if (identical(dg$fit_method, "posterior")) {
      "posterior-integrated"
    } else {
      "point-estimate plug-in"
    }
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
    rt_cols <- c("Level", "RatingRows", if ("WeightSum" %in% names(rt)) "WeightSum", "ObsCount", "ObsAvg", "FairM", "Estimate", "ModelSE", "RealSE",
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
        "DecisionEligible (aliased as PassAvailable) counts persons eligible for pass/fail classification, including verified extreme totals at interior cutoffs via monotone dominance (subject to min_obs_for_decision, default 2). FiniteMeasureCount counts finite logit measures. ExtremeResolved counts unanchored JML extreme totals resolved by monotone dominance; ExtremeExcluded counts extremes left pending (blocked support or insufficient exposure). Borderline counts use conditional MML posterior exceedance (EAP) or signed profile likelihood ratio / discrete one-sided boundary tail probability (WLE/CML/JML) as recorded in ProbabilityBasis, with misfit-inflated Real scale; EAP_WLE_Discordant and ExtremeShrinkageReversal flag cohort-shrinkage sensitivity under MML EAP. CutLogit is unavailable if no cutoff can be inverted or if individual thresholds differ. CutLogitMin and CutLogitMax give the range of available thresholds.",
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
      for (i in seq_len(nrow(rt))) {
        r_id <- rt$Level[i]
        rows_scored <- sprintf("- **Ratings scored**: %d%s", rt$RatingRows[i],
          if ("WeightSum" %in% names(rt)) paste0(" (weight sum = ", format(rt$WeightSum[i], trim = TRUE), ")") else "")
        if (reviewing) {
          rows <- rt_obs_ids == rt_raw_levels[i]
          obs_avg <- if (is.finite(rt$ObsAvg[i])) rt$ObsAvg[i] else
            mean(.tidymfrm_obs_col(dg$observations, "Observed")[rows])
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
          sprintf(if (r_pos_i) {
            "- **Leniency (`Sign = +1`)**: %.3f logits on the fitted scale (`ModelSE = %.3f`, `RealSE = %.3f`). Higher values indicate more lenient ratings."
          } else {
            "- **Severity**: %.3f logits on the fitted scale (`ModelSE = %.3f`, `RealSE = %.3f`). Higher values indicate stricter ratings."
          }, rt$Estimate[i], rt$ModelSE[i], rt$RealSE[i]),
          cons_line,
          sprintf("- **Suggested focus**: %s %s", rt$RecommendedAction[i], residual_note),
          ""
        )
      }
    }
  }

  if (any(lengths(details) > 0L)) {
    sec <- c(sec, "## Additional Diagnostic Tables", "")
    for (heading in names(details)) {
      table <- details[[heading]]
      if (NROW(table)) sec <- c(sec, paste0("### ", heading), "", .tidymfrm_fmt_df_md(table, digits = digits), "")
    }
  }
  if (length(interpretation)) sec <- c(sec, "## Interpretation notes", "", paste0("- ", interpretation), "")
  md_out <- paste(sec, collapse = "\n")
  final_out <- if (format == "html") .tidymfrm_md_to_html(md_out, title = title) else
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
