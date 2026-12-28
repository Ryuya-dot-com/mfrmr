.selection_example <- function(eligible = 5:6) {
  d <- expand.grid(Person = 1:4, Rater = c("A","B"), Criterion = 1:2)
  d$Score <- c(3,4,1,2, 2,2,3,1, 2,2,3,5, 4,3,2,1)
  selected <- c(5,6,4,7) %in% eligible
  initial <- d[d$Rater == "A", ]
  initial$Selected <- selected[initial$Person]
  list(data = d[d$Rater == "A" | selected[d$Person], ],
       sel = list(assignment = "random", sharing = "score", ledger = initial,
                  probability = as.numeric(0:10 %in% eligible)))
}

.selection_audit <- function(x, ...) {
  check_mfrm_connectivity(x$data, "Person", c("Rater", "Criterion"), "Score",
    rating_min = 0, rating_max = 5, selection = x$sel, ...)
}

test_that("a connected pair can lose all conditional information on the observed path", {
  x <- .selection_example(5)
  a <- .selection_audit(x)
  expect_true(a$connected)
  expect_identical(a$selection$history, "matched")
  expect_identical(a$selection$path$Status, "fixed_given_total")
  expect_equal(a$selection$path$Mobile, 0)
  expect_equal(a$selection$by_total$Selected, c(0,1,0,0))
  expect_identical(a$selection$methods$Status, c("candidate","withhold","review"))
  expect_output(print(a), "No conditional severity information")
  expect_output(print(summary(a)), "fixed_given_total")
  expect_null(summary(a)$selection$records)
  expect_identical(summary(unserialize(serialize(a, NULL))), summary(a))
  x <- .selection_example()
  b <- .selection_audit(x, model = "PCM", step_facet = "Criterion")
  expect_identical(b$selection$path$Status, "identified")
  expect_equal(b$selection$path$Mobile, 2)
  expect_false(b$selection$path$Boundary)
  expect_identical(b$selection$methods$Status[2], "withhold")
  x$data <- x$data[rev(seq_len(nrow(x$data))), ]
  x$sel$ledger <- x$sel$ledger[8:1, ]
  expect_identical(.selection_audit(x)$selection, b$selection)
  # Partial swaps certify the comparison even when no whole-vector swap is possible.
  x$data$Score[x$data$Rater == "B"] <- c(1,1,1,1)
  expect_identical(.selection_audit(x)$selection$path$Status, "identified")
})

test_that("selection history includes unselected people and verifies each initial mark", {
  x <- .selection_example()
  x$data$Score[c(1,7)] <- c(2,3)
  a <- .selection_audit(x)$selection
  expect_identical(a$history, "inconsistent")
  expect_true(a$records$LostOrChanged[1])
  expect_true(all(a$methods$Status == "withhold"))
  x <- .selection_example()
  x$data <- x$data[x$data$Rater == "B" | x$data$Person > 2, ]
  expect_equal(sum(.selection_audit(x)$selection$records$LostOrChanged), 2)
  x <- .selection_example()
  x$sel$ledger <- x$sel$ledger[x$sel$ledger$Selected, ]
  expect_equal(sum(.selection_audit(x)$selection$records$MissingOriginal), 2)
  x <- .selection_example()
  x$sel$probability[6] <- 0
  expect_true(.selection_audit(x)$selection$records$RuleMismatch[1])
  x$sel$ledger <- NULL
  expect_identical(.selection_audit(x)$selection$history, "unverified")
  expect_identical(.selection_audit(x)$selection$methods$Status[1], "withhold")
  x$sel$probability <- c(1,0)
  expect_error(.selection_audit(x), "per possible first total")
  x$sel <- list(sharing = "quota", probability = .25)
  expect_error(.selection_audit(x), "quota")
  x$sel <- list(sharing = "unknown", extra = TRUE)
  expect_error(.selection_audit(x), "named list")
})

test_that("equal overlap and pooled scores cannot establish the selection rule", {
  d <- data.frame(Person = c(1:6,5:6), Rater = rep(c("A","B","A","B"), each = 2),
                  Score = c(0,1,4,5,3,4,1,2))
  audit <- function(assignment, sharing = "random") {
    check_mfrm_connectivity(d, "Person", "Rater", "Score", rating_min = 0, rating_max = 5,
        response_id = "Person", double_scoring = TRUE,
        selection = list(assignment = assignment, sharing = sharing))
  }
  a <- audit("background")
  b <- audit("random")
  u <- audit("unknown", "unknown")
  expect_identical(a$double_scoring, b$double_scoring)
  expect_equal(a$selection$screen$Difference, -6)
  expect_equal(a$selection$screen$SE, sqrt(.5))
  expect_true(a$selection$screen$Flag)
  expect_identical(a$selection$methods$Status, c("review","candidate","review"))
  expect_identical(b$selection$methods$Status, c("candidate","candidate","review"))
  expect_identical(u$selection$methods$Status, rep("review",3))
  expect_identical(u$selection$path$Status, "unknown_path")
  expect_output(print(summary(u)), "does not identify")
  d <- d[1:4, ]
  expect_warning(disconnected <- audit("random"), "Missing intermediate")
  expect_identical(disconnected$selection$methods$Status, c("review","withhold","withhold"))
})

test_that("independent thinning, exponential sampling and top quotas are distinct", {
  x <- .selection_example(6:7)
  x$sel$probability <- rep(.25,11)
  expect_identical(.selection_audit(x)$selection$methods$Status[2], "candidate")
  x$sel$probability <- .2 * 4^((0:10)/10)
  a <- .selection_audit(x)$selection
  expect_identical(a$methods$Status[2], "withhold")
  expect_equal(diff(log(a$probability)), rep(log(4)/10, 10))
  expect_equal(a$screen$Difference, 2)
  x$sel$sharing <- "quota"
  x$sel$probability <- NULL
  expect_identical(.selection_audit(x)$selection$path$Status, "joint_quota")
  x$sel$assignment <- "background"
  expect_identical(.selection_audit(x)$selection$methods$Status[1], "review")
  x <- .selection_example()
  x$sel$sharing <- "quota"
  x$sel$probability <- NULL
  expect_identical(.selection_audit(x)$selection$history, "inconsistent")
})

test_that("conditional support requires common rater steps and unambiguous decisions", {
  x <- .selection_example()
  expect_error(.selection_audit(x, model = "PCM", step_facet = "Rater",
                                rater_facet = c(judge = "Rater")), "criterion PCM")
  x$sel$ledger$Selected[1] <- NA
  a <- .selection_audit(x)$selection
  x$sel$ledger <- x$sel$ledger[8:1, ]
  expect_identical(.selection_audit(x)$selection, a)
  expect_identical(a$history, "inconsistent")
  expect_equal(sum(a$by_total$Decisions), 3)
  expect_equal(sum(a$by_total$Selected), 1)
  x <- .selection_example()
  x$sel$ledger$Selected[1] <- FALSE
  expect_error(.selection_audit(x), "one decision")
  d <- data.frame(Person = rep(1:2, 2), Rater = rep(c("A","B"), each = 2), Score = c(1,2,0,1))
  a <- check_mfrm_connectivity(d, "Person", "Rater", "Score", rating_min = 0, rating_max = 2,
          selection = list(assignment = "random", sharing = "random"))
  expect_true(a$selection$path$Boundary)
  expect_identical(a$selection$methods$Status[2], "withhold")
})
