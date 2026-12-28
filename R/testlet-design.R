# Nested groups use the original within-person order of the numerical integration.
.testlet_blocks <- function(df, testlet, p_idx) {
  has_t2 <- length(testlet) == 2L
  rows_by_p <- split(seq_len(nrow(df)), p_idx)

  p_t1_counts <- integer(length(rows_by_p))
  t1_t2_counts <- list()
  sub_row_indices <- list()

  for (pi in seq_along(rows_by_p)) {
    pr <- rows_by_p[[pi]]
    t1_vals <- df[[testlet[1L]]][pr]
    u_t1 <- unique(t1_vals)
    p_t1_counts[pi] <- length(u_t1)

    for (t1_v in u_t1) {
      tr <- pr[t1_vals == t1_v]
      if (has_t2) {
        t2_vals <- df[[testlet[2L]]][tr]
        u_t2 <- unique(t2_vals)
        t1_t2_counts[[length(t1_t2_counts) + 1L]] <- length(u_t2)
        for (t2_v in u_t2) {
          br <- tr[t2_vals == t2_v]
          sub_row_indices[[length(sub_row_indices) + 1L]] <- br
        }
      } else {
        t1_t2_counts[[length(t1_t2_counts) + 1L]] <- 1L
        sub_row_indices[[length(sub_row_indices) + 1L]] <- tr
      }
    }
  }

  n_child <- unlist(t1_t2_counts, use.names = FALSE)
  block_ptr <- c(0L, cumsum(n_child))
  leaf_size <- lengths(sub_row_indices)
  parent_size <- diff(c(0, cumsum(leaf_size))[1L + block_ptr])
  counts <- function(i, children, sizes) {
    data.frame(Stage = i, Block = unname(testlet[i]), Parents = length(children),
               SplitParents = sum(children >= 2L), Blocks = length(sizes),
               RepeatedBlocks = sum(sizes >= 2L), WithinPairs = sum(choose(sizes, 2)))
  }
  stages <- counts(1L, p_t1_counts, parent_size)
  if (has_t2) stages <- rbind(stages, counts(2L, n_child, leaf_size))
  stages$DeepestPairs <- stages$WithinPairs - c(stages$WithinPairs[-1L], 0)
  stages <- .testlet_replication(stages)
  problems <- character()
  if (!stages$Replicated[1L]) problems <- sprintf(
    "Testlet estimation requires multiple '%s' blocks in at least 2 persons and at least 2 blocks with repeated ratings (observed %d persons and %d repeated blocks).",
    testlet[1L], stages$SplitParents[1L], stages$RepeatedBlocks[1L])
  if (has_t2 && !stages$Replicated[2L]) problems <- c(problems, sprintf(
    "2-stage testlet estimation requires multiple '%s' sub-blocks within at least 2 '%s' blocks and at least 2 sub-blocks with repeated ratings (observed %d split blocks and %d repeated sub-blocks).",
    testlet[2L], testlet[1L], stages$SplitParents[2L], stages$RepeatedBlocks[2L]))
  list(stages = stages, problems = problems, entries = sub_row_indices,
       person_ptr = c(0L, cumsum(p_t1_counts)), block_ptr = block_ptr)
}

# Both minima apply separately. Equality is a prompt to inspect the design.
.testlet_replication <- function(stages) {
  n <- pmin(stages$SplitParents, stages$RepeatedBlocks)
  stages$Replicated <- n >= 2L
  stages$AtMinimum <- n == 2L
  stages
}

.testlet_print_minimum <- function(stages) {
  for (i in which(stages$AtMinimum %in% TRUE)) {
    why <- c(if (stages$SplitParents[i] == 2L) "two parents with multiple blocks",
             if (stages$RepeatedBlocks[i] == 2L) "two blocks with multiple ratings")
    cat(sprintf("Stage %d (%s) meets the minimum with %s. Check variance precision.\n",
                i, stages$Block[i], paste(why, collapse = " and ")))
  }
}

# Older fits retained the normalized rows but did not store stage counts.
.testlet_stages <- function(fit) {
  if (!is.null(fit$block_design)) return(.testlet_replication(fit$block_design))
  pr <- fit$prep
  if (is.null(pr$retained_data)) return(NULL)
  ids <- pr$retained_data[[pr$person_col]]
  .testlet_blocks(pr$retained_data, pr$testlet_cols, match(ids, unique(ids)))$stages
}

.testlet_design_result <- function(blocks, kept, omitted, person, duplicates, nonunit) {
  leaf <- integer(length(kept))
  leaf[unlist(blocks$entries, use.names = FALSE)] <-
    rep.int(seq_along(blocks$entries), lengths(blocks$entries))
  children <- diff(blocks$block_ptr)
  rows <- data.frame(InputRow = kept, Person = person,
                     Block = rep.int(seq_along(children), children)[leaf])
  if (nrow(blocks$stages) == 2L) rows$SubBlock <- leaf
  structure(list(stages = blocks$stages, replication_ok = !length(blocks$problems),
                 problems = blocks$problems, rows = rows, omitted_rows = omitted,
                 duplicate_rows = duplicates, nonunit_weights = nonunit),
            class = "mfrm_testlet_design")
}

#' Check Within-Person Replication Before Testlet Calibration
#'
#' Uses the grouping and retained rating rows of [fit_mfrm_testlet()] without
#' estimating a model. Specify stages from outer to inner within a person.
#' This checks replication only. It does not establish identification,
#' connectivity, numerical stability or suitability of the grouping.
#'
#' @details A stage requires at least two parent units with multiple blocks and at
#' least two blocks with multiple ratings. The first parents are persons.
#' At the second stage each outer block is a parent. The two counts at
#' each stage are separate. The estimator still checks category support,
#' the model specification and calibration readiness.
#'
#' For `testlet = "Rater"`, all ratings by the same rater for a person
#' share a block, even across tasks. With `c("Task", "Rater")` each
#' rater block is local to one person's task. The parent block is shared by
#' all raters of that task. A crossed random effect shared by the same rater
#' across persons is outside both specifications.
#'
#' If a stage fails, use the row map to find which blocks lack replication.
#' A simpler grouping changes which ratings share a random effect. Use it
#' only if it still represents the dependence expected from the design.
#' Report the stage order, retained rows and both replication counts per
#' stage. Duplicating a rating cannot supply independent evidence.
#'
#' @inheritParams fit_mfrm_testlet
#' @return A `mfrm_testlet_design` list. `stages` counts parent units, parents
#'   with multiple children, blocks, blocks containing repeated observations,
#'   and unordered pairs sharing a block at each stage. `DeepestPairs` counts
#'   only pairs whose deepest common stage is this one. `AtMinimum` marks a
#'   passing stage where either replication count equals two. `replication_ok` and
#'   `problems` summarize the replication checks. `rows` maps input row numbers
#'   to person and block identifiers local to this call. `omitted_rows`,
#'   `duplicate_rows` and `nonunit_weights` describe the input.
#' @examples
#' d <- load_mfrmr_data("example_agreement")
#' a <- check_mfrm_testlet_design(d, testlet = c("Task", "Rater"),
#'                                facets = c("Task", "Rater"))
#' a$stages
#' head(a$rows)
#' # Each person-task-rater combination has just one rating.
#' # Several raters per task do not replicate ratings within a rater block.
#' a$problems
#' stopifnot(!a$replication_ok, a$stages$RepeatedBlocks[2] == 0)
#'
#' # A shared task effect answers a different question. Check it separately.
#' b <- check_mfrm_testlet_design(d, testlet = "Task", facets = c("Task", "Rater"))
#' b$stages
#' stopifnot(b$replication_ok, identical(a$rows$InputRow, b$rows$InputRow))
#' @export
check_mfrm_testlet_design <- function(data, person = "Person", testlet = NULL,
                                      facets = NULL, score = "Score", weight = NULL,
                                      missing = c("omit", "error"),
                                      repeated_ratings = c("review", "independent"),
                                      rating_levels = NULL) {
  missing <- .mfrm_match_missing(missing, c("omit", "error"))
  .testlet_prepare_data(data, person, testlet, facets, score, weight = weight,
                        missing = missing, repeated_ratings = match.arg(repeated_ratings),
                        design_only = TRUE, rating_levels = rating_levels)
}

#' @rdname check_mfrm_testlet_design
#' @param x Result of `check_mfrm_testlet_design()`.
#' @param ... Reserved for print methods.
#' @export
print.mfrm_testlet_design <- function(x, ...) {
  cat(sprintf("Within-person design: %d ratings, %d persons, %d rows omitted.\n",
              nrow(x$rows), length(unique(x$rows$Person)), length(x$omitted_rows)))
  print(x$stages, row.names = FALSE)
  .testlet_print_minimum(x$stages)
  if (length(x$duplicate_rows)) cat("Rows in repeated rating cells:", length(x$duplicate_rows), "\n")
  if (x$nonunit_weights) cat("Pair counts use rows, without multiplying by weights.\n")
  if (length(x$problems)) cat(x$problems, sep = "\n")
  invisible(x)
}
