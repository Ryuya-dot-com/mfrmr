# Run from the repository root: Rscript --vanilla scripts/check-reference-alt.R
local({
  hook <- normalizePath("pkgdown/post-reference.R", mustWork = TRUE)
  folder <- tempfile("mfrmr-reference-alt-")
  dir.create(folder)
  previous <- setwd(folder)
  on.exit({ setwd(previous); unlink(folder, recursive = TRUE) })
  run_hook <- function() sys.source(hook, envir = new.env(parent = globalenv()))
  page <- function(topic, n, alt = rep("", n)) {
    file <- paste0(topic, ".html")
    writeLines(c("<!DOCTYPE html><html><head><title>Example</title></head><body>",
      '<img class="logo" src="logo.png" alt="">',
      '<p id="keep">Keep &amp; preserve <a href="other.html">links</a>.</p>',
      sprintf('<span class="r-plt img"><img src="%s-%d.png" alt="%s"></span>',
        topic, seq_len(n), alt), "</body></html>"), file)
    file
  }
  get_alt <- function(file) xml2::xml_attr(
    xml2::xml_find_all(xml2::read_html(file), "//span/img"), "alt")
  without_alt <- function(file) {
    html <- xml2::read_html(file)
    images <- xml2::xml_find_all(html, "//span/img")
    xml2::xml_attr(images, "alt") <- ""
    as.character(html)
  }
  file <- page("mfrm_analysis", 2L)
  run_hook()
  alt <- get_alt(file)
  stopifnot(grepl("Wright map", alt[1]), grepl("A used 2 to 8", alt[2]),
            grepl("Zeros mark allowed grades", alt[2]))
  unlink(file)
  file <- page("plot.mfrm_fit", 9L)
  run_hook()
  alt <- get_alt(file)
  stopifnot(length(alt) == 9L, all(nzchar(alt)),
    grepl("R04 on Content", alt[1]), grepl("Pearson residuals", alt[2]),
    grepl("legend below", alt[3]), grepl("notes explain step offsets", alt[4]),
    grepl("half-logit bins", alt[5]), grepl("Background bands", alt[6]),
    grepl("Compact Wright", alt[7]), grepl("Bands behind the person dots", alt[7]),
    grepl("89%", alt[8]), grepl("R04 on Content", alt[9]),
    grepl("Tile colors", alt[9]), grepl("Fair average", alt[9]),
    !any(grepl("right axis|calibration means", alt[c(7, 9)])))
  unlink(file)

  file <- page("plot.tidymfrm", 2L)
  run_hook()
  stopifnot(grepl("Wright", get_alt(file)[1]), grepl("16 pass", get_alt(file)[2]))
  unlink(file)
  file <- page("compute_information", 3L)
  run_hook()
  alt <- get_alt(file)
  stopifnot(grepl("16 observed", alt[1L]), grepl("0.30 logits", alt[1L], fixed = TRUE),
            grepl("Content by R01 and R02", alt[2L]), grepl("0.85 logits", alt[2L], fixed = TRUE),
            grepl("All four raters", alt[3L]), grepl("plus 0.2 logits for R04", alt[3L], fixed = TRUE))
  unlink(file)
  file <- page("compute_person_fit_indices", 1L)
  run_hook()
  stopifnot(grepl("-1.96 and 1.96", get_alt(file), fixed = TRUE))
  unlink(file)
  file <- page("estimate_bias", 1L)
  run_hook()
  stopifnot(grepl("unadjusted 95 percent t", get_alt(file)),
    grepl("0.90 logits", get_alt(file), fixed = TRUE),
    grepl("no cell is flagged after Holm adjustment", get_alt(file)))
  unlink(file)
  file <- page("fit_mfrm_drift", 1L)
  run_hook()
  stopifnot(grepl("three rating occasions", get_alt(file)),
    grepl("R01 between the second and third", get_alt(file)))
  unlink(file)
  file <- page("mfrm_group_contrasts", 2L)
  run_hook()
  stopifnot(grepl("Bonferroni", get_alt(file)[1]), grepl("outside both", get_alt(file)[2]))
  unlink(file)

  file <- page("check_mfrm_connectivity", 7L)
  run_hook()
  alt <- get_alt(file)
  stopifnot(length(alt) == 7L, all(nzchar(alt)),
    grepl("2 of 6 individual ability", alt[1]),
    grepl("disjoint criterion pairs", alt[2]),
    grepl("rank deficit one", alt[7]))
  unlink(file)

  file <- page("as_ggplot", 3L, c("Authored description", "", ""))
  before <- without_alt(file)
  run_hook()
  stopifnot(identical(get_alt(file)[1], "Authored description"),
    all(nzchar(get_alt(file))), identical(before, without_alt(file)))
  hash <- tools::md5sum(file)
  run_hook()
  stopifnot(identical(hash, tools::md5sum(file)))
  unlink(file)

  file <- page("mfrm_g_study", 2L)
  run_hook()
  alt <- get_alt(file)
  stopifnot(grepl("Projected Phi", alt[1]), grepl("four criteria, three raters", alt[1]),
    grepl("displayed target of 0.80", alt[1], fixed = TRUE),
    grepl("saved target remains 0.75", alt[1], fixed = TRUE),
    grepl("Projected G", alt[2]), grepl("fixed, weighted rubric", alt[2]),
    grepl("Only S3 exceeds 0.80 for both", alt[2], fixed = TRUE))
  unlink(file)

  file <- page("mfrm_d_study", 1L)
  run_hook()
  stopifnot(grepl("W minus V", get_alt(file)),
    grepl("no uncertainty intervals", get_alt(file)))
  unlink(file)

  file <- page("mfrm_d_study", 6L)
  run_hook()
  alt <- get_alt(file)
  stopifnot(all(nzchar(alt)), grepl("GENOVA", alt[4]),
    grepl("original-source", alt[4]), grepl("equally weighted", alt[5]),
    grepl("SEM", alt[6]))
  unlink(file)

  for (pair in list(
    c("read_mfrm_posterior", "plot.mfrm_posterior_summary"),
    c("recommend_mfrm_design", "plot.mfrm_design_recommendation"))) {
    files <- vapply(pair, page, character(1), n = 1L)
    run_hook()
    stopifnot(nzchar(get_alt(files[1])),
      identical(get_alt(files[1]), get_alt(files[2])))
    unlink(files)
  }

  # ggplot2 is optional in these examples. Test both actual image sequences.
  for (n in c(7L, 9L)) {
    file <- page("plot.mfrm_multivariate_d_study", n)
    run_hook()
    alt <- get_alt(file)
    equal_position <- if (n == 7L) 5L else 6L
    stopifnot(all(nzchar(alt)), grepl("equally weighted", alt[equal_position]),
      grepl("SEM", alt[equal_position + 1L]))
    stopifnot(grepl("contributions", alt[n]))
    if (n == 9L) stopifnot(grepl("SEM", alt[5]),
      grepl("equally weighted", alt[8]))
    unlink(file)
  }
  for (n in c(3L, 4L)) {
    file <- page("plot.mfrm_multivariate_gstudy", n)
    run_hook()
    stopifnot(all(nzchar(get_alt(file))),
      grepl("Variance-covariance", get_alt(file)[3]))
    unlink(file)
  }
  for (n in c(1L, 2L)) {
    file <- page("mfrmr_model_maps", n)
    run_hook()
    stopifnot(all(nzchar(get_alt(file))), grepl("Wright", get_alt(file)[1]))
    if (n == 2L) stopifnot(grepl("posterior Infit", get_alt(file)[2]))
    unlink(file)
  }
  for (case in list(c("new_plot", 1L), c("compute_information", 2L), c("plot.mfrm_fit", 3L),
                    c("plot.mfrm_fit", 8L), c("mfrm_g_study", 3L))) {
    file <- page(case[1], as.integer(case[2]))
    hash <- tools::md5sum(file)
    error <- tryCatch({run_hook(); NULL}, error = identity)
    stopifnot(inherits(error, "error"),
      grepl("Review reference figure descriptions", conditionMessage(error)),
      identical(hash, tools::md5sum(file)))
    unlink(file)
  }
  file <- page("as_ggplot", 3L)
  html <- xml2::read_html(file)
  images <- xml2::xml_find_all(html, "//span/img")
  xml2::xml_attr(images, "src") <- rev(xml2::xml_attr(images, "src"))
  xml2::write_html(html, file)
  error <- tryCatch({run_hook(); NULL}, error = identity)
  stopifnot(inherits(error, "error"))
  unlink(file)
  # A future renderer can supply its own alt text without a map entry.
  file <- page("new_plot", 1L, "Supplied by the renderer")
  run_hook()
  stopifnot(identical(get_alt(file), "Supplied by the renderer"))
  cat("Reference alt-text checks passed: preservation, repeat application,",
    "optional plot sequences, and refusal of unmapped empty descriptions.\n")
})
