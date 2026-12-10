#' Look up FACETS report terms in mfrmr
#'
#' Choose a table by the question it answers. The lookup names the returned
#' object and column, gives its units or interpretation, and identifies terms
#' that have no direct equivalent. The guide works offline.
#'
#' @param table A FACETS table number (7, 13 or 14), for example `13` or
#'   `"Table 13"`. Omit it for the index or use `"all"` for all terms.
#' @return A data frame. The index gives the question and official manual URL
#'   for each table. A lookup gives the table number, FACETS term, mfrmr output
#'   component and column, and a reading note. Missing components and columns
#'   indicate that a term has no direct counterpart.
#' @details
#' Table 7 describes each element. The guide uses non-person facets such as
#' raters. For person measures, inspect `fit$person` and its scoring method.
#' For numerical comparisons with ordinary FACETS calibration, use ordinary
#' JML and align sign, anchors, units, active ratings, category rules and
#' treatment of extremes. Infit and Outfit entries refer to plug-in measures.
#'
#' For Tables 13 and 14, use [estimate_bias()] with `method = "local"`.
#' In `interaction_facets = c("Rater", "Criterion")`, Rater is the target.
#' Table 13 asks how a rater departs from their overall severity on one
#' criterion. Table 14 compares the same rater on two criteria. Each reported
#' SE conditions on the calibration. Read `InferenceStatus` before using a
#' test. Match FACETS Prob. to `pValue` and report any multiplicity adjustment.
#'
#' The Table 13 manual describes count minus two as an approximation for the
#' cell test. In a unit-weight FACETS 4.5.3 JML run on the bundled
#' `example_bias` data, R04 on Accuracy had 24 ratings and 23 printed df.
#' mfrmr also returns 23. Table 14 uses a separate two-context df calculation.
#' @references
#' Linacre, J. M. Facets online manual:
#' [Table 7](https://www.winsteps.com/facetman64/table7.htm),
#' [Table 13](https://www.winsteps.com/facetman64/table13.htm),
#' [Table 14](https://www.winsteps.com/facetman64/table14.htm), and
#' [t-statistics](https://www.winsteps.com/facetman64/t-statistics.htm).
#' @examples
#' mfrmr_output_guide()
#' mfrmr_output_guide(13)[c("Term", "Output", "Column")]
#' fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
#' bias <- estimate_bias(fit, interaction_facets = c("Rater", "Criterion"))
#' subset(bias$table, LevelA == "R04" & LevelB == "Accuracy",
#'        select = c(ObsCount, ObsExpAvg, BiasSize, df, pValue, pAdj))
#' @export
mfrmr_output_guide <- function(table = NULL) {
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
