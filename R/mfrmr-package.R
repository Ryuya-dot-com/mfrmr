#' mfrmr: Many-Facet Ordered-Response Modeling in R
#'
#' @description
#' Analyze ordered ratings involving raters, tasks and criteria. The package
#' provides measurement models, observed-score assessment planning and rater
#' feedback. Choose a route from the question; these are not compulsory stages
#' of a single analysis.
#'
#' @useDynLib mfrmr, .registration = TRUE
#'
#' @section Choose an analysis route:
#' - **Measurement:** [describe_mfrm_data()] reviews rating rows and the design;
#'   [fit_mfrm()] estimates Person abilities, facet effects and category steps
#'   within the selected model's scope. Read `summary(fit)$readiness` before
#'   interpreting the estimates. The example below starts with bundled ratings.
#' - **Assessment planning:** [mfrm_g_study()] estimates observed-score variance
#'   components; [mfrm_d_study()] compares specified rater/task plans. Neither
#'   requires an MFRM fit. G/Phi refer to the declared score and replication plan.
#' - **Rater feedback:** [interrater_agreement()] describes agreement,
#'   [diagnose_mfrm()] reviews supported response-fit diagnostics, and
#'   [estimate_bias()] / [analyze_dff()] address specified interaction/group
#'   questions. Severity, agreement and fit are different targets.
#'
#' @section Learning and reference:
#' See [mfrmr_messages] for errors, warnings and withheld results and
#' [mfrmr_migration] for comparisons with earlier versions.
#' Use `vignette("mfrmr-workflow", package = "mfrmr")` for a first analysis
#' and importing your own ratings. The model-choice, G-theory, visual-diagnostics
#' and reporting tutorials address the corresponding decisions; list installed
#' tutorials with `vignette(package = "mfrmr")`.
#'
#' Use [mfrm_workflow()] to connect stages and [mfrm_group_contrasts()]
#' for group comparisons on the observed panel.
#' Function help gives the installed version's arguments, calculations and
#' limitations. Additional packages are required only by the features that name
#' them in their help. Cite `citation("mfrmr")` and the methods actually used.
#'
#' @section Saved analyses:
#' Keep complete result objects with [base::saveRDS()] and record the package
#' version and analysis settings. Reopening with [base::readRDS()] does not
#' update the original calibration. Check [mfrmr_migration] before refitting
#' or using [mfrm_calibration_bundle()] to score against a fixed calibration.
#'
#' @section Interpretation:
#' Model, estimator, score coding, assignment and uncertainty assumptions must
#' match the intended use. A returned estimate, numerical convergence and an
#' available interval are separate results. The specialist help and returned
#' status/reason fields state the applicable restrictions; a review flag is
#' not an automatic judgment of rater quality or fairness.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' wf <- mfrm_analysis(
#'   ratings,
#'   person = "Person",
#'   facets = c("Rater", "Criterion"),
#'   score = "Score",
#'   model = "RSM", method = "MML", rating_min = 1, rating_max = 4
#' )
#' # Check whether the calibration is ready before reading the rater table.
#' glance(wf)[c("connected", "converged", "inference_status")]
#' # Compare locations in logits. Infit near one indicates residual
#' # variation near its model expectation. A flag calls for review.
#' tidy(wf, "raters")[c("term", "estimate", "std.error", "fit_basis", "infit_mnsq")]
#' # Keep these details with the original ratings for a methods section.
#' summary(wf)$methods_specification
#' @importFrom utils combn data globalVariables head modifyList packageVersion
#' @importFrom utils read.csv tail write.csv
#' @importFrom graphics abline arrows axis barplot dotchart hist image legend lines mtext plot plot.new points rect segments text title
#' @importFrom stats cutree hclust kmeans nlminb optim optimHess optimize qt
#' @importFrom utils zip
#' @importFrom gtable gtable_add_cols gtable_add_grob gtable_add_rows gtable_matrix
#' @importFrom rlang .data
#' @importFrom stats ave confint na.omit optim p.adjust pchisq predict pt qnorm rnorm sd setNames uniroot
#'
#' @name mfrmr-package
"_PACKAGE"
