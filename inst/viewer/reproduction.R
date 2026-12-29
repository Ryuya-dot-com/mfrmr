pack_input <- function(data, path = NULL) {
  bytes <- if (is.null(path)) {
    lines <- utils::capture.output(utils::write.csv(data, row.names = FALSE))
    charToRaw(enc2utf8(paste0(paste(lines, collapse = "\n"), "\n")))
  } else readBin(path, "raw", n = file.size(path))
  list(sha = digest::digest(bytes, algo = "sha256", serialize = FALSE),
       text = base64enc::base64encode(memCompress(bytes, type = "gzip")))
}

restore_input <- function(text, sha, roster = FALSE) {
  bytes <- memDecompress(base64enc::base64decode(text), type = "gzip")
  if (!identical(sha, digest::digest(bytes, algo = "sha256", serialize = FALSE)))
    stop("The embedded data do not match the saved SHA-256 fingerprint.")
  read_ratings(bytes, roster)
}

input_code <- function(name, x) {
  start <- seq.int(1L, nchar(x$text), by = 96L)
  lines <- substring(x$text, start, start + 95L)
  paste0(name, ' <- restore_input(paste(c(\n  "',
    paste(lines, collapse = '",\n  "'), '"), collapse = ""),\n  "',
    x$sha, '", roster = ', name == "roster", ')')
}

attach_audit <- function(p, x, input_file, roster, plan_file) {
  a <- p$params
  p$input <- input_file
  p$roster <- roster
  p$roster_input <- plan_file
  work <- p$overlap$response_id
  p$audit <- viewer_audit(x, p$ratings, a$person, a$facets, a$score, work, roster)
  ids <- c(a$person, a$facets)
  p$use_plan <- !is.null(roster) && !anyDuplicated(roster[ids]) && !length(setdiff(work, ids))
  p$plan_note <- if (is.null(roster))
    "No assignment plan supplied. An absent row cannot be counted from the ratings file alone."
  else if (p$use_plan)
    "The model also checks the plan against retained ratings. A missing score leaves an input row but no usable rating."
  else
    paste("The plan is used for this audit only. The model's plan check requires one planned row per unit and facet combination",
          "without a separate response ID. Review the assignment process before using intervals.")
  p
}

history_code <- function(history) {
  paste(c("# Decisions for the current input, including earlier attempts.",
          "# The code below runs the final analysis and selected outputs.",
          paste0("analysis_history <- ", paste(deparse(history), collapse = "\n")),
          "print(analysis_history)"), collapse = "\n")
}

setting_text <- function(p) {
  a <- p$params
  paste(c(paste("Unit", a$person), paste("Score", a$score), paste("Facets", paste(a$facets, collapse = ", ")),
          paste("Grades", paste(p$grades, collapse = ", ")),
          if (nzchar(p$missing)) paste("Missing", p$missing),
          if (length(p$overlap)) paste("Rater and response", p$overlap$rater_facet, p$overlap$response_id),
          model_label(a), a$method, if (length(a$step_facet)) paste("Thresholds", a$step_facet),
          if (length(a$slope_facet)) paste("Discrimination", a$slope_facet),
          if (p$sample) examples[[p$example]]$label,
          if (!is.null(p$roster)) paste("Plan SHA-256", p$roster_input$sha) else "No plan"), collapse = " / ")
}

write_utf8 <- function(text, file) writeLines(enc2utf8(text), file, useBytes = TRUE)

replay_link <- function(code) {
  tags$a(href = paste0("data:text/plain;charset=utf-8;base64,",
          base64enc::base64encode(charToRaw(enc2utf8(code)))),
         download = "analysis.R", "Save R script with embedded data")
}
