# Internal offline lookup for FACETS Table 7, 13 and 14 column mappings.
# Used by export_facets_tables(); reader-facing tables live in the Fair Average guide.
.mfrm_output_guide <- function(table = NULL) {
  numbers <- c(7L, 13L, 14L)
  if (is.null(table)) {
    return(data.frame(
      Table = numbers,
      Question = c("Where is each element on the scale and how well does it fit?",
                   "How far does one cell depart from its overall calibration?",
                   "How does one target differ between two contexts?"),
      Manual = sprintf("https://www.winsteps.com/facetman64/table%d.htm", numbers)
    ))
  }
  key <- sub("^table +", "", tolower(trimws(as.character(table))))
  if (length(key) != 1L || !key %in% c("all", numbers))
    stop("Choose FACETS table 7, 13, 14, or 'all'.", call. = FALSE)
  path <- system.file("references", "facets_output_guide.csv", package = "mfrmr", mustWork = TRUE)
  guide <- utils::read.csv(path, na.strings = "", stringsAsFactors = FALSE)
  if (key != "all") guide <- guide[guide$Table == as.integer(key), , drop = FALSE]
  rownames(guide) <- NULL
  guide
}
