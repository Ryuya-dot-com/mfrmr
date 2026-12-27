scoring_log <- function() {
  data.frame(Person = c(rep("p", 7), "q", "q"), Essay = c(rep("A", 6), "B", "A","A"),
             Rater = c("a","b","a","b","a","a","c","a","c"),
             Trait = c("x","x","y","y","x","x","x","x","y"),
             Round = c(1,1,1,1,2,2,1,1,1), Score = c(1,2,0,1,2,2,1,0,1))
}
audit_log <- function(x, occasion = "Round", ...) {
  check_mfrm_connectivity(x, "Person", c("Rater", "Trait"), NULL,
                          rater_facet = "Rater", response_id = "Essay",
                          scoring_occasion = occasion, ...)
}

test_that("double scoring distinguishes responses, common traits and same-rater repeats", {
  d <- scoring_log()
  x <- audit_log(d)
  a <- x$double_scoring
  expect_identical(a, audit_log(d[9:1, ])$double_scoring)
  expect_equal(summary(x), a$overview)
  expect_output(print(x), "1 of 3 responses")
  expect_output(print(x), "Rescores: 1")
  expect_equal(unlist(a$overview, use.names = FALSE), c(9,2,3,5,3,5,1,2,1,3,2,0,2,1,1,1))
  expect_equal(a$pairs, data.frame(RaterA="a", RaterB="b", SharedResponses=1L, SharedCells=2L))
  expect_equal(a$responses$Raters, c(2,1,2))
  expect_equal(a$raters$Responses, c(2,1,2))
  expect_equal(a$raters$SharedResponses, c(1,1,0))
  expect_equal(a$raters$Partners, c(1,1,0))
  expect_equal(a$cells$Rows, c(4,2,1,1,1))
  expect_equal(a$cells$Rescores, c(1,0,0,0,0))
  expect_equal(a$cells$DuplicateRows, c(1,0,0,0,0))
  expect_equal(a$records$Rater[a$records$Rescores>0], "a")
  expect_equal(a$records$Rows[a$records$DuplicateRows>0], 3L)
  expect_error(plot(x), "score-free")
  expect_null(a$without_common)
  b <- audit_log(d, NULL)
  expect_true(is.na(summary(b)$DuplicateRows) && is.na(summary(b)$Rescores))
  expect_output(print(b), "Supply scoring_occasion")
  expect_equal(summary(b)$RepeatRows, 2)
  expect_equal(summary(audit_log(d[0, ]))$Rows, 0)
})

test_that("double-scoring removal drops all criteria and preserves inactive raters", {
  d <- scoring_log()
  d$Trait[9] <- "x"
  d <- rbind(d, transform(d[1,], Rater="c"), transform(d[7,], Rater="a"))
  a <- audit_log(d)$double_scoring
  expect_equal(a$overview$MaxPairShare, 3/5)
  expect_equal(a$overview$DirectPairs, 3)
  expect_equal(a$without_common$membership, c(a=1L,b=NA_integer_,c=1L))
  expect_equal(a$without_common$n_remaining, 2)
  expect_output(print(audit_log(d)), "1 rater.*no rows")
  all_shared <- audit_log(d[c(1:6,10), ])$double_scoring
  expect_true(all(is.na(all_shared$without_common$membership)))
  expect_equal(all_shared$without_common$n_components, 0)
})

test_that("the scored audit uses retained rows before graph deduplication", {
  d <- scoring_log()
  run <- function(d, ...) check_mfrm_connectivity(d, "Person", c("Rater","Trait"), "Score",
      rater_facet="Rater", response_id="Essay", design_rank=FALSE, ...)
  expect_warning(prior <- run(d), "Repeated person-facet cells")
  expect_null(prior$double_scoring)
  expect_warning(x <- run(d, scoring_occasion="Round"), "Repeated person-facet cells")
  expect_identical(x$graph, prior$graph)
  expect_equal(x$double_scoring, audit_log(d)$double_scoring)
  expect_equal(summary(x, "response")$double_scoring, x$double_scoring$overview)
  expect_equal(summary(x, "response")$pair_counts$Direct, 2)
  expect_equal(x$double_scoring$overview$DirectPairs, 1)
  d$Score[6] <- NA
  expect_warning(expect_warning(y <- run(d, double_scoring=TRUE), "Omitted 1"),
                 "Repeated person-facet cells")
  expect_equal(y$double_scoring, audit_log(d[-6, ], NULL)$double_scoring)
  expect_error(run(d, scoring_occasion="Score"), "distinct")
})

test_that("tuple keys and explicit column roles protect different scoring units", {
  d <- scoring_log()[1:2, ]
  d$Person <- c("p\rA","p")
  d$Essay <- c("a","A\ra")
  expect_equal(summary(audit_log(d))$SharedResponses, 0)
  expect_error(audit_log(transform(d, Essay = c(1, 1 + 1e-15))), "character IDs")
  expect_error(audit_log(transform(d, Essay = NA)), "finite")
  expect_error(audit_log(transform(d, Trait = " ")), "Blank")
  expect_error(audit_log(d, "Trait"), "separate")
  expect_error(audit_log(d, "Essay"), "separate")
  expect_error(audit_log(d, rating_min=0), "assignment")
  expect_error(audit_log(d, double_scoring=FALSE), "TRUE")
  expect_error(audit_log(d, double_scoring=1), "logical|TRUE")
})
