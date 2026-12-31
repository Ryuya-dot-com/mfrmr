.mfrm_dataset_names <- c(
  example_core = "mfrmr_example_core", example_bias = "mfrmr_example_bias",
  example_operational = "mfrmr_example_operational", study1 = "ej2021_study1",
  study2 = "ej2021_study2", combined = "ej2021_combined",
  study1_itercal = "ej2021_study1_itercal", study2_itercal = "ej2021_study2_itercal",
  combined_itercal = "ej2021_combined_itercal", example_agreement = "mfrmr_example_agreement",
  example_gtheory_crossed = "mfrmr_example_gtheory_crossed",
  example_gtheory_nested = "mfrmr_example_gtheory_nested",
  example_operational_design = "mfrmr_example_operational_design")

#' Legacy synthetic MFRM datasets inspired by Eckes and Jin (2021)
#'
#' Use the study-specific tables to examine rater workloads. Before pooling,
#' compare raw ID counts with counts of distinct study and ID pairs.
#' Record the exact key and package version, especially for a sensitivity
#' variant. The stored rows are the reproducible input.
#'
#' Synthetic many-facet rating datasets in long format.
#' All datasets include one row per observed rating.
#'
#' Available data objects:
#' - `ej2021_study1`
#' - `ej2021_study2`
#' - `ej2021_combined`
#' - `ej2021_study1_itercal`
#' - `ej2021_study2_itercal`
#' - `ej2021_combined_itercal`
#'
#' @format A data.frame with 5 columns:
#' \describe{
#'   \item{Study}{Study label (`"Study1"` or `"Study2"`).}
#'   \item{Person}{Person/respondent identifier.}
#'   \item{Rater}{Rater identifier.}
#'   \item{Criterion}{Criterion facet label.}
#'   \item{Score}{Observed category score.}
#' }
#' @source Simulated for this package with design settings informed by Eckes
#' and Jin (2021). The Eckes & Jin (2021) Method section reports the
#' following design parameters that motivated the synthetic versions
#' shipped here: Study 1 had 307 examinees (149 males, 158 females), 18
#' raters (4 males, 14 females), and 3 criteria (global impression, task
#' fulfillment, linguistic realization) on a 4-category rating scale (TDN
#' levels rescored 1-4); Study 2 had 206 examinees (66 males, 140 females),
#' 12 raters (1 male, 11 females), and 9 criteria on the same 4-category
#' scale. The packaged datasets reproduce these
#' (examinees, raters, criteria, categories) shapes but use simulated
#' responses, so they are not the real TestDaF data.
#'
#' @references
#' Eckes, T., & Jin, K.-Y. (2021). Measuring rater centrality effects in
#' writing assessment: A Bayesian facets modeling approach.
#' \emph{Psychological Test and Assessment Modeling, 63}(1), 65--94.
#' @details
#' Naming convention:
#' - `study1` / `study2`: separate simulation studies
#' - `combined`: row-bind of study1 and study2
#' - `_itercal`: legacy synthetic sensitivity variant. These objects can differ
#'   in observed rows as well as scores and should not be interpreted as a
#'   controlled one-parameter recalibration.
#'
#' Use [load_mfrmr_data()] for programmatic selection by key.
#'
#' @section Data dimensions:
#' \tabular{lrrrr}{
#'   \strong{Dataset} \tab \strong{Rows} \tab \strong{Persons} \tab \strong{Raters} \tab \strong{Criteria} \cr
#'   study1 \tab 1842 \tab 307 \tab 18 \tab 3 \cr
#'   study2 \tab 3287 \tab 206 \tab 12 \tab 9 \cr
#'   combined \tab 5129 \tab 307 \tab 18 \tab 12 \cr
#'   study1_itercal \tab 1842 \tab 307 \tab 18 \tab 3 \cr
#'   study2_itercal \tab 3341 \tab 206 \tab 12 \tab 9 \cr
#'   combined_itercal \tab 5183 \tab 307 \tab 18 \tab 12
#' }
#' Score range: 1--4 (four-category rating scale).
#'
#' For the combined rows, `Persons` and `Raters` count unique raw labels.
#' Treating the two Study labels as distinct namespaces would instead give 513
#' person labels and 30 rater labels, but would leave two unlinked components.
#'
#' @section Provenance and limits:
#' These are legacy synthetic datasets whose stored responses reproduce the
#' dimensions described above. The exact response-generation code and random
#' seed are not available, so the objects must not be used as parameter-recovery
#' evidence or as evidence for a particular generating distribution. The
#' separately stored `_itercal` objects can differ in observed rows as well as
#' scores; they are legacy variants, not empirical calibration standards or a
#' controlled one-parameter recalibration.
#'
#' @section Combined-data caution:
#' The `combined` objects reuse `P001`--`P206` and `R01`--`R12` across the two
#' study labels. A combined analysis is meaningful only when those labels encode
#' an intended cross-study identity and an explicit anchor or linking design
#' establishes a common scale. Prefixing `Person` and `Rater` by `Study` removes
#' accidental label collisions, but it creates disconnected study components
#' and does not by itself establish a common scale. Analyze the studies
#' separately unless the linking design has been specified and reviewed. The
#' combined datasets are not beginner workflow examples or direct-fit examples.
#'
#' @section Interpreting output:
#' The study-specific datasets are in long format and can be passed to
#' [fit_mfrm()] after confirming column-role mapping. The `combined` objects
#' require a reviewed identity and anchor/linking design before a joint fit;
#' row-binding or prefixing identifiers alone does not create a common scale.
#'
#' @section Typical workflow:
#' 1. Inspect available datasets with `load_mfrmr_data("list")`.
#' 2. Load one dataset using [load_mfrmr_data()].
#' 3. Fit and diagnose with [fit_mfrm()] and [diagnose_mfrm()].
#'
#' @examples
#' data("ej2021_study1", package = "mfrmr")
#' head(ej2021_study1)
#' # Count ratings per rater before interpreting a sparse design.
#' range(table(ej2021_study1$Rater))
#'
#' # Repeated labels alone cannot establish shared identities across studies.
#' both <- load_mfrmr_data("combined")
#' table(both$Study)
#' c(raw_ids = length(unique(both$Person)),
#'   study_specific_ids = nrow(unique(both[c("Study", "Person")])))
#' stopifnot(nrow(unique(both[c("Study", "Rater")])) == 30L)
#' @name ej2021_data
#' @aliases ej2021_study1 ej2021_study2 ej2021_combined
#' @aliases ej2021_study1_itercal ej2021_study2_itercal ej2021_combined_itercal
NULL

#' Synthetic many-facet rating examples
#'
#' Choose the table by assignment design. Count unique people for group
#' sizes and distinct raters per person for workload comparisons. Counting
#' rows also counts repeated criteria. Record the data key and the declared
#' rubric bounds 1 to 4.
#'
#' Compact synthetic many-facet datasets sized to exercise the documented
#' workflow. Their dimensions are not evidence of sample-size adequacy for an
#' applied study.
#'
#' Available data objects:
#' - `mfrmr_example_operational`
#' - `mfrmr_example_operational_design` (see [mfrmr_example_operational_design])
#' - `mfrmr_example_core`
#' - `mfrmr_example_bias`
#'
#' @format A data.frame with 6 columns:
#' \describe{
#'   \item{Study}{Example dataset label (`"OperationalExample"`,
#'     `"ExampleCore"`, or `"ExampleBias"`).}
#'   \item{Person}{Person/respondent identifier.}
#'   \item{Rater}{Rater identifier.}
#'   \item{Criterion}{Criterion facet label.}
#'   \item{Score}{Observed category score on a four-category scale (`1`--`4`).}
#'   \item{Group}{Balanced grouping label (`"A"` / `"B"`). It is neutral in
#'     the operational and core examples; the bias example has the planted
#'     group structure described below.}
#' }
#' @source Synthetic documentation data generated from rating-scale Rasch facet
#'   designs with fixed seeds. Generator scripts are maintained under
#'   `data-raw/` for this release in the public source repository.
#'   These are synthetic examples, not empirical records.
#' @details
#' `mfrmr_example_operational` is the primary applied teaching example. It has
#' a connected but incomplete two-rater assignment, moderately unequal rater
#' workloads, and six planned criterion-level omissions. Scores are sampled
#' directly from stated RSM category probabilities. The six unobserved ratings
#' are absent rows in the long data rather than `NA` scores. Each group contains
#' 24 persons, and three omissions in each group leave 141 observed rows for
#' Group A and 141 for Group B. The balanced `Group` variable has no effect in
#' the generating model; random observed differences may still occur.
#'
#' `mfrmr_example_core` is an idealized complete crossing generated from a
#' single latent trait plus rater and criterion main effects. It is useful as a
#' fast deterministic example, but it is not representative of routine
#' incomplete operational assignment.
#'
#' `mfrmr_example_bias` instead uses a balanced partial two-rater assignment.
#' Group A and B latent means are -0.1 and 0.1 logits, respectively, with a
#' common SD of 0.9. It also contains:
#' - a planted `Group x Criterion` effect (`Group B` is advantaged by 1.2
#'   logits on `Language`)
#' - a planted `Rater x Criterion` interaction (`R04 x Accuracy` lowers the
#'   linear predictor by 1.2 logits)
#'
#' The planted shifts apply to the linear predictor. A raw mean difference
#' in rubric points also reflects group composition and assignment. Detection
#' in this sample depends on the analysis and sampling variation.
#'
#' @section Data dimensions:
#' \tabular{lrrrrr}{
#'   \strong{Dataset} \tab \strong{Rows} \tab \strong{Persons} \tab \strong{Raters} \tab \strong{Criteria} \tab \strong{Groups} \cr
#'   example_operational \tab 282 \tab 48 \tab 6 \tab 3 \tab 2 \cr
#'   example_core \tab 768 \tab 48 \tab 4 \tab 4 \tab 2 \cr
#'   example_bias \tab 384 \tab 48 \tab 4 \tab 4 \tab 2
#' }
#'
#' @section Suggested usage:
#' - Use `mfrmr_example_operational` for the beginner data-to-report workflow
#'   and for inspecting incomplete but connected assignment.
#' - Use `mfrmr_example_core` for fast, idealized checks and examples that
#'   specifically require complete crossing.
#' - Use `mfrmr_example_bias` for [analyze_dff()], `plot(x, type = "pathway")`,
#'   and [estimate_bias()].
#'
#' All three objects can be loaded either with [load_mfrmr_data()] or directly
#' with `data()`, for example
#' `data("mfrmr_example_operational", package = "mfrmr")`.
#'
#' @examples
#' data("mfrmr_example_operational", package = "mfrmr")
#' ratings <- mfrmr_example_operational
#' table(ratings$Score)
#' # Each group has 141 ratings from 24 people.
#' table(ratings$Group)
#' table(unique(ratings[c("Person", "Group")])$Group)
#' # Count distinct raters, regardless of the number of criteria they scored.
#' raters_per_person <- function(d) rowSums(table(d$Person, d$Rater) > 0)
#' table(raters_per_person(ratings))
#' table(raters_per_person(load_mfrmr_data("example_core")))
#' table(raters_per_person(load_mfrmr_data("example_bias")))
#' @name mfrmr_example_data
#' @aliases mfrmr_example_operational mfrmr_example_core mfrmr_example_bias
NULL

#' Planned assignment roster for the operational example
#'
#' Compare the planned cells with retained observations using person, rater
#' and criterion together. Here each missing cell has no input row. The
#' rater and criterion breakdowns count the same omissions, so sum within
#' one facet only. Never assign a zero score to an absent row.
#'
#' A score-free roster declaring all Person x Rater x Criterion cells planned
#' for `mfrmr_example_operational`. Pass it to the `expected_design` argument of
#' [describe_mfrm_data()] to distinguish the six expected-but-unobserved cells
#' from combinations that were never assigned.
#'
#' @format A data.frame with 288 rows and 5 columns:
#' \describe{
#'   \item{Study}{Example dataset label (`"OperationalExample"`).}
#'   \item{Person}{Person/respondent identifier.}
#'   \item{Rater}{Planned rater identifier.}
#'   \item{Criterion}{Planned criterion label.}
#'   \item{Group}{Balanced grouping label (`"A"` / `"B"`).}
#' }
#' @source Synthetic assignment roster generated with the operational example
#'   by `data-raw/make-operational-example.R`. It contains no empirical records
#'   and no fabricated scores.
#' @details
#' The roster contains 288 planned cells. The observed
#' `mfrmr_example_operational` table contains 282 rows, so an explicit design
#' comparison identifies six planned omissions. Extra roster columns such as
#' `Study` and `Group` are ignored unless they are named as model facets.
#'
#' @examples
#' data("mfrmr_example_operational", package = "mfrmr")
#' data("mfrmr_example_operational_design", package = "mfrmr")
#' review <- describe_mfrm_data(
#'   mfrmr_example_operational,
#'   person = "Person",
#'   facets = c("Rater", "Criterion"),
#'   score = "Score",
#'   expected_design = mfrmr_example_operational_design
#' )
#' # No explicit missing scores, yet six assigned ratings are absent.
#' stopifnot(!anyNA(mfrmr_example_operational$Score))
#' coverage <- summary(review)$structural_missingness
#' coverage[c("ExpectedCells", "MatchedCells", "MissingExpectedCells")]
#' by_rater <- subset(review$missing_by_level, Facet == "Rater")
#' by_rater[c("Level", "ExpectedCells", "AbsentCells", "ExcludedCells")]
#' stopifnot(sum(by_rater$AbsentCells) == coverage$MissingExpectedCells)
#' @name mfrmr_example_operational_design
NULL

#' List packaged ordered-response MFRM datasets
#'
#' @param details If `FALSE` (default), return the backward-compatible
#'   character vector of dataset keys. If `TRUE`, return a catalog describing
#'   the intended teaching role and design of each dataset accepted by
#'   [load_mfrmr_data()].
#'
#' @return A character vector of dataset keys accepted by [load_mfrmr_data()],
#'   or, when `details = TRUE`, a data.frame with `Key`, `Rows`, `Persons`,
#'   `Raters`, `Criteria`, `CountBasis`, `PrimaryUse`, `Design`, and
#'   `Empirical`.
#' @details
#' Use this helper when you want to select packaged data programmatically
#' (e.g., inside scripts, loops, or interactive-application wrappers).
#' The catalogue includes [mfrmr_gtheory_data] and [mfrmr_agreement_data].
#' Inspect their score columns and observational units before use.
#'
#' Typical pattern:
#' 1. call `load_mfrmr_data("list")` to see available keys.
#' 2. pass one key to [load_mfrmr_data()].
#'
#' @section Interpreting output:
#' With `details = FALSE`, returned values are canonical dataset keys accepted
#' by [load_mfrmr_data()]. With `details = TRUE`, use `PrimaryUse` and
#' `Design` to distinguish the applied teaching example from idealized,
#' planted-effect diagnostic, and larger sparse-design datasets. `CountBasis`
#' states whether person/rater counts use raw labels or Study-prefixed labels.
#' Every bundled dataset is synthetic rather than empirical.
#'
#' @section Typical workflow:
#' 1. Capture keys in a script (`keys <- load_mfrmr_data("list")`).
#' 2. Select one key by index or name.
#' 3. Load data via [load_mfrmr_data()] and continue analysis. Treat a
#'    `combined` key as a design-review object, not as a direct-fit example.
#'
#' @seealso [load_mfrmr_data()], [ej2021_data]
#' @examples
#' library(mfrmr)
#'
#' # See the names accepted by load_mfrmr_data()
#' load_mfrmr_data("list")
#'
#' # Compare the purpose and design of the available datasets
#' catalog <- load_mfrmr_data("list", details = TRUE)
#' catalog[, c("Key", "PrimaryUse", "Design")]
#'
#' # Choose one dataset
#' ratings <- load_mfrmr_data("example_operational")
#' head(ratings)
#' @rdname load_mfrmr_data
list_mfrmr_data <- function(details = FALSE) {
  if (!is.logical(details) || length(details) != 1L || is.na(details)) {
    stop("`details` must be TRUE or FALSE.", call. = FALSE)
  }
  keys <- names(.mfrm_dataset_names)
  if (!isTRUE(details)) return(keys)

  catalog <- data.frame(
    Key = keys[seq_len(9L)],
    Rows = c(768L, 384L, 282L, 1842L, 3287L, 5129L, 1842L, 3341L, 5183L),
    Persons = c(48L, 48L, 48L, 307L, 206L, 307L, 307L, 206L, 307L),
    Raters = c(4L, 4L, 6L, 18L, 12L, 18L, 18L, 12L, 18L),
    Criteria = c(4L, 4L, 3L, 3L, 9L, 12L, 3L, 9L, 12L),
    CountBasis = c(
      rep("unique labels", 5L),
      "raw labels; 513 persons and 30 raters when Study-prefixed",
      rep("unique labels", 2L),
      "raw labels; 513 persons and 30 raters when Study-prefixed"
    ),
    PrimaryUse = c(
      "Idealized fast examples",
      "DFF and bias demonstrations with planted effects",
      "Beginner applied workflow",
      "Unequal-workload sparse-design review",
      "Larger sparse-design review",
      "Identity/linking design review; not direct fit",
      "Legacy synthetic variant review",
      "Legacy synthetic variant review",
      "Identity/linking sensitivity review; not direct fit"
    ),
    Design = c(
      "Complete crossing; no planned omissions",
      "Balanced two-rater assignment; planted non-null effects",
      "Connected two-rater assignment; six planned omissions",
      "Two raters per person; highly unequal rater workloads",
      "Two raters per person; incomplete criterion coverage",
      "Overlapping IDs; requires explicit anchors/linking for a common scale",
      "Legacy Study 1 variant; rows and scores can differ",
      "Legacy Study 2 variant; rows and scores can differ",
      "Overlapping IDs; requires explicit anchors/linking for a common scale"
    ),
    Empirical = FALSE,
    stringsAsFactors = FALSE
  )
  extras <- keys[-seq_len(9L)]
  purposes <- c("Rater agreement with repeated contexts", "Crossed multivariate G-Study",
    "Nested multivariate G-Study", "Planned rating assignments; contains no scores")
  designs <- c("Long ratings; Person x Task defines the rating unit",
    "Wide Content and Organization outcomes; crossed raters and tasks",
    "Wide Content and Organization outcomes; raters nested within tasks",
    "Complete planned roster for example_operational")
  extra_rows <- lapply(seq_along(extras), function(i) {
    d <- getExportedValue("mfrmr", .mfrm_dataset_names[[extras[i]]])
    count <- function(column) if (column %in% names(d)) length(unique(d[[column]])) else NA_integer_
    data.frame(Key = extras[i], Rows = nrow(d), Persons = count("Person"), Raters = count("Rater"),
      Criteria = count("Criterion"), CountBasis = "unique labels; absent columns reported as NA",
      PrimaryUse = purposes[i], Design = designs[i], Empirical = FALSE)
  })
  .mfrm_bind_rows(c(list(catalog), extra_rows))
}

#' Load a packaged ordered-response MFRM dataset
#'
#' Choose an example by its design. Record the key and package version.
#' Matching labels in separate synthetic studies do not link people or raters.
#' In the catalogue, `Rows` counts records, including missing scores. `Raters`
#' counts raw labels. In the nested example, three labels stand for 18
#' task-specific raters. Check `CountBasis` and `Design` before pooling.
#' @param details Set to `TRUE` only for `name = "list"` or `NULL` to return the catalogue.
#' @param name Dataset key. One of the values from `load_mfrmr_data("list")`. If
#'   omitted, the backward-compatible default is `"example_core"`; new code
#'   should pass a key explicitly.
#'
#' @return A dataset data.frame, available keys, or an annotated catalogue.
#' @details
#' For a first MFRM analysis, run
#' `ratings <- load_mfrmr_data("example_operational")`. This reads data already
#' included in mfrmr; no CSV, download or data-generation code is needed.
#' `ratings` is a name you choose for the returned table. It is not a second
#' dataset to create. Older examples may name the same object `toy` or `d`.
#' Start by reading `head(ratings)`, `names(ratings)` and `table(ratings$Score)`.
#'
#' `load_mfrmr_data("<key>")` is the canonical loader for packaged
#' ordered-response MFRM datasets and the entry point used across the package help and
#' vignettes. The equivalent base-R alternative
#' `data("<object-name>", package = "mfrmr")` remains available for users
#' who prefer the full `data()` spelling; both paths return identical
#' data frames.
#'
#' Rating tables contain person/facet identifiers and a score. G-Study tables
#' have multiple outcome columns; the planned roster has no observed score.
#' Some datasets, such as the packaged documentation examples, also include
#' auxiliary variables like `Group` for DIF/bias demonstrations.
#' The supplied ratings are synthetic teaching data, not empirical records.
#' For observed-score G-theory examples with multiple score columns, see
#' [mfrmr_gtheory_data]; for agreement examples, see [mfrmr_agreement_data].
#' Load them with `example_gtheory_crossed`, `example_gtheory_nested`,
#' `example_agreement`, or `example_operational_design`; inspect their column roles.
#'
#' @section Interpreting output:
#' Rating datasets return a long-format `data.frame`. The rating-example and
#' study-specific keys are ready for [fit_mfrm()] after checking role and score
#' mappings. The `combined` keys are design-review objects: overlapping IDs or
#' simple Study-based prefixes do not establish a common measurement scale, so
#' an explicit identity, anchor, or linking design is required before a joint
#' fit is interpretable.
#'
#' @section Typical workflow:
#' 1. list valid names with `load_mfrmr_data("list")`.
#' 2. load one dataset key with `load_mfrmr_data(name)`.
#' 3. fit a model with [fit_mfrm()] and inspect with `summary()` / `plot()`.
#'
#' @seealso `load_mfrmr_data("list")`, [ej2021_data]
#' @examples
#' library(mfrmr)
#'
#' # Use catalogue keys to choose a score table and its matching roster.
#' catalogue <- load_mfrmr_data("list", details = TRUE)
#' keys <- c("example_operational", "example_operational_design")
#' catalogue[catalogue$Key %in% keys, c("Key", "Rows", "Persons", "PrimaryUse")]
#' ratings <- load_mfrmr_data("example_operational")
#' roster <- load_mfrmr_data("example_operational_design")
#' head(ratings)
#' table(ratings$Rater, ratings$Score)
#' stopifnot("Score" %in% names(ratings), !"Score" %in% names(roster))
#'
#' # Optional: base R's data() loads the same dataset under its full name
#' data("mfrmr_example_operational", package = "mfrmr")
#' identical(ratings, mfrmr_example_operational) # TRUE: both contain the same data
#' @export
load_mfrmr_data <- function(name = "example_core", details = FALSE) {
  if (!is.logical(details) || length(details) != 1L || is.na(details))
    stop("details must be TRUE or FALSE.", call. = FALSE)
  if (is.null(name) || identical(tolower(name), "list")) return(list_mfrmr_data(details))
  if (details) stop("details = TRUE is only available for the dataset list.", call. = FALSE)
  key <- match.arg(tolower(name), choices = names(.mfrm_dataset_names))
  getExportedValue("mfrmr", .mfrm_dataset_names[[key]])
}

#' Synthetic crossed and nested data for learning G theory
#'
#' Choose the design according to who rated each task. For a composite,
#' report the score weights and inspect the `Composite` rows separately
#' from each subscore. `G` concerns relative standing and `Phi` concerns
#' absolute decisions. Both project reliability under the assumed design.
#'
#' Existing tutorial examples supplied as ready-to-load tables. Load one with
#' `load_mfrmr_data("example_gtheory_crossed")`, then assign it
#' to a shorter name such as `ratings`. No simulation code is needed to run
#' the G-study or D-study examples.
#'
#' @format Two data frames with five columns: `Person`, `Rater`, `Task`,
#'   `Content`, and `Organization`. Each row is one Person-by-Rater-by-Task
#'   rating cell; the last two columns are continuous numeric scores.
#'   `mfrmr_example_gtheory_crossed` has 1,920 rows (40 Persons, eight common
#'   raters and six common tasks). `mfrmr_example_gtheory_nested` has 540 rows
#'   (30 Persons, six tasks and three raters per task).
#' @details
#' In the crossed example, the same rater ID denotes the same rater on every
#' task. In the nested example, `R1`, `R2`, `R3` are local labels: the pair
#' `Task` and `Rater` identifies a rater, giving 18 raters in total. Declare
#' `nesting = c(Rater = "Task")` for that example. Persons are crossed with
#' all tasks and rater teams in both examples.
#'
#' The scores were constructed from independent normal random effects for
#' every source in the respective design. The nested example correlates the
#' two score components within each source. These are fictional unbounded
#' continuous scores, not ordered rubric categories or MFRM ability estimates.
#' Their design and sample sizes demonstrate the functions; they do not establish
#' that an assessment's assumptions or estimation precision are adequate.
#' @source The existing crossed G-theory tutorial (seed 24) and nested
#'   G-study help example (seed 2027). Their unchanged generation recipes are
#'   retained in `data-raw/make-teaching-data.R` in the source repository.
#' @seealso [mfrm_g_study()], [mfrm_d_study()], [load_mfrmr_data()]
#' @examples
#' data("mfrmr_example_gtheory_crossed", package = "mfrmr")
#' ratings <- mfrmr_example_gtheory_crossed
#' head(ratings)
#' g <- mfrm_g_study(ratings, scores = c("Content", "Organization"),
#'   person = "Person", rater = "Rater", task = "Task")
#' g$component_diagnostics
#' # Compare two and four raters at three tasks, holding score weights fixed.
#' d <- mfrm_d_study(g,
#'   design_grid = data.frame(Raters = c(2, 4), Tasks = 3),
#'   weights = c(Content = .5, Organization = .5))
#' summary(d)
#' subset(d$coefficients, Kind == "Composite", select = c(Raters, Tasks, G, Phi))
#'
#' # In the nested example, each task has its own team of three.
#' nested <- load_mfrmr_data("example_gtheory_nested")
#' c(labels = length(unique(nested$Rater)),
#'   raters = nrow(unique(nested[c("Task", "Rater")])))
#' @name mfrmr_gtheory_data
#' @aliases mfrmr_example_gtheory_crossed mfrmr_example_gtheory_nested
NULL

#' Synthetic ratings illustrating agreement, offsets and missing scores
#'
#' Compare `ExactAgreement` with `AdjacentAgreement` (within one category)
#' for each rater pair. Report the number of shared responses `N`, the
#' declared categories and the kappa weighting rule. High adjacent
#' agreement can conceal a systematic offset.
#'
#' Ready-to-load data from the rating-agreement tutorial. Six Persons complete
#' two Tasks, with up to three Raters on each response. Load with
#' `data("mfrmr_example_agreement", package = "mfrmr")`.
#'
#' @format A data frame with 35 rows and four columns:
#'   `Person`, `Task`, `Rater`, and `Score`. Each row is one rater's rating of
#'   one Person's response to one Task. Scores use the declared categories 0--3.
#' @details
#' Rater R2 always scores one category above R1, so their rankings agree but
#' their scores differ. R3 has two deliberately different scores, one missing
#' score (P06/T2) and one absent row (P02/T2). There are 34 observed scores.
#' Missing ratings are not zero scores; an absent row alone does not identify
#' whether a rating was planned. Use `unit = c("Person", "Task")` to match
#' responses. `unit = "Person"` would mix two different responses.
#'
#' These are constructed teaching data, not empirical records, expert standards
#' or evidence of a method's performance in a population.
#' @source Existing data from the rating-agreement tutorial. The deterministic
#'   construction is retained in `data-raw/make-teaching-data.R` in the source
#'   repository.
#' @seealso [interrater_agreement()], [load_mfrmr_data()]
#' @examples
#' data("mfrmr_example_agreement", package = "mfrmr")
#' ratings <- mfrmr_example_agreement
#' head(ratings)
#' with(ratings, table(Rater, Score, useNA = "ifany"))
#' agreement <- interrater_agreement(ratings, rater = "Rater",
#'   unit = c("Person", "Task"), score = "Score", categories = 0:3,
#'   weights = "quadratic")
#' # Two pairs share 10 responses. R1 and R2 share 12.
#' agreement$table
#' pair <- subset(agreement$table, Rater1 == "R1" & Rater2 == "R2")
#' # Every score is within one category, yet no score matches exactly.
#' stopifnot(pair$N == 12, pair$ExactAgreement == 0, pair$AdjacentAgreement == 1)
#' @name mfrmr_agreement_data
#' @aliases mfrmr_example_agreement
NULL
