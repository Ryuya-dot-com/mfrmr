audit_viewer <- new.env(parent = baseenv())
for (file in c("analysis.R", "audit.R")) {
  sys.source(system.file("viewer", file, package = "mfrmr", mustWork = TRUE), audit_viewer)
}

test_that("the assignment plan identifies six absent rows even with no missing scores", {
  d <- mfrmr::mfrmr_example_operational
  plan <- mfrmr::mfrmr_example_operational_design
  facets <- c("Rater", "Criterion")
  kept <- audit_viewer$prepare_ratings(d, "Person", "Score", facets, 1, 4)
  audit <- audit_viewer$viewer_audit
  z <- audit(d, kept, "Person", facets, "Score", roster = plan)
  expect_equal(z$counts, c(input = 282, retained = 282, missing = 0, duplicates = 0,
                           planned = 288, absent = 6, unplanned = 0))
  expect_identical(z$summary$Rows, unname(z$counts))
  expect_true(all(z$rows$Plan == "Matched"))
  expect_equal(z$absent[["Plan row"]], c(1, 36, 65, 142, 168, 233))
  expect_equal(z$absent$Rater, sprintf("R%02d", 1:6))
  expect_false(any(c("Group", "Study", "Score") %in% names(z$absent)))
  replay <- eval(parse(text = deparse(audit)), new.env(parent = baseenv()))
  expect_identical(replay(d, kept, "Person", facets, "Score", roster = plan), z)
})

test_that("a row audit retains missing codes, input order and response IDs", {
  raw <- data.frame("Unit ID" = c("001", "001", "01", "001", "01"),
                    Judge = "J", Take = c("x", "y", "x", "y", "z"),
                    Grade = c("", "99.0", "NA", "2.0", NA), Private = "omit",
                    row.names = c("a", "c", "f", "d", "e"), check.names = FALSE)
  kept <- audit_viewer$prepare_ratings(raw, "Unit ID", "Grade", "Judge", 0, 3, "99", "Take")
  z <- audit_viewer$viewer_audit(raw, kept, "Unit ID", "Judge", "Grade", "Take")
  expect_equal(unname(z$counts), c(5, 1, 4, 1, NA, NA, NA))
  expect_equal(z$rows[["Input row"]], 1:5)
  expect_identical(z$rows[["Unit ID"]], raw[["Unit ID"]])
  expect_identical(z$rows$Grade, raw$Grade)
  expect_identical(z$rows[["Repeated IDs"]], c(FALSE, TRUE, FALSE, TRUE, FALSE))
  expect_equal(which(z$rows$Status == "Retained"), 4L)
  expect_true(all(z$rows$Plan == "Not checked"))
  expect_false("Private" %in% names(z$rows))
  expect_equal(nrow(z$absent), 0L)
  expect_error(audit_viewer$viewer_audit(raw, kept, "Unit ID", "Judge", "Grade", "Take",
                                         raw[c("Unit ID", "Judge")]), "Take")
})

test_that("plan shortfalls and surpluses count repeated assignments without guessing a row", {
  d <- data.frame(id = c("A", "A", "B", "C", "C", "D", "E"), judge = 1L,
                  grade = c("2", "", "", "2", "1", "99.0", "3"))
  plan <- data.frame(judge = "1", id = c("A", "B", "F", "B", "C", "F", "E", "B", "C"))
  check <- function(raw, roster) {
    kept <- audit_viewer$prepare_ratings(raw, "id", "grade", "judge", 0, 3, "99")
    audit_viewer$viewer_audit(raw, kept, "id", "judge", "grade", roster = roster)
  }
  z <- check(d, plan)
  expect_equal(unname(z$counts), c(7, 4, 3, 2, 9, 4, 2))
  expect_equal(z$rows$Plan, c(rep("Surplus for these IDs", 2), "Shortfall for these IDs",
                              rep("Counts match", 2), "Unplanned", "Matched"))
  expect_equal(z$rows[["Planned for IDs"]], c(1, 1, 3, 2, 2, 0, 1))
  expect_equal(sort(z$absent$id), c("B", "B", "F", "F"))
  expect_true(all(is.na(z$absent[["Plan row"]][z$absent$id == "B"])))
  expect_equal(z$absent[["Plan row"]][z$absent$id == "F"], c(3, 6))
  reversed <- check(d[7:1, ], plan[9:1, ])
  expect_identical(reversed$counts, z$counts)
  expect_identical(reversed$rows$Plan, rev(z$rows$Plan))
  for (bad in c(NA, "NA", "", "A ", " A")) {
    expect_error(check(d, transform(plan, id = replace(id, 1, bad))), "plan column 'id'")
  }
  expect_error(check(d, plan[0, ]), "at least one")
})

test_that("ID separators and column names cannot change audit matches", {
  raw <- data.frame(Plan = c("a b", "a", "01", "1"), Status = c("c", "b c", "c", "c"),
                    "Input row" = 1:4, check.names = FALSE)
  kept <- audit_viewer$prepare_ratings(raw, "Plan", "Input row", "Status", 1, 4)
  z <- audit_viewer$viewer_audit(raw, kept, "Plan", "Status", "Input row", work = "Plan",
                                 roster = raw[c(2, 3), ])
  expect_equal(z$rows$Plan, c("Unplanned", "Matched", "Matched", "Unplanned"))
  expect_identical(z$rows$Plan.1, raw$Plan)
  expect_false(anyDuplicated(names(z$rows)) > 0L)
  expect_equal(nrow(z$absent), 0L)
})
