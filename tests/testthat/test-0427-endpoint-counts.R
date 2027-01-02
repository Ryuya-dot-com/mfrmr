test_that("ID normalization preserves clean keys and audits blanks and whitespace", {
  d <- data.frame(Person = I(c(-0, 3, NA_real_)), Task = 1:3,
                  Rater = ordered(c(" A", "B", " A")), Form = c("Y", "X", "Y"),
                  Group = c(TRUE, FALSE, NA))
  normalize <- function(x) mfrmr:::.mfrm_normalize_ids(x, names(x))
  out <- normalize(d)
  expect_identical(out$trimmed, c(Person = 0L, Task = 0L, Rater = 2L, Form = 0L, Group = 0L))
  expect_identical(out$data$Person, c("0", "3", NA_character_))
  expect_identical(out$data$Rater, ordered(c("A", "B", "A")))
  expect_identical(out$data[c("Task", "Form", "Group")], d[c("Task", "Form", "Group")])
  d$Form[2L] <- ""
  expect_error(normalize(d), "Blank Form ID at row 2")
  d$Form[2L] <- "\t\r\n"
  expect_error(normalize(d), "Blank Form ID at row 2")
  d$Form[2L] <- " \u8a66\u9a13\t"
  expect_identical(normalize(d)$data$Form[2L], "\u8a66\u9a13")
  d$Person[1L] <- 2^53
  expect_error(normalize(d), "Unsafe numeric ID")
})

test_that("near endpoints and separation use current ratings after a reload", {
  d <- load_mfrmr_data("example_core")
  low <- which(d$Rater == "R01")
  high <- which(d$Rater == "R02")
  d$Score[low] <- 1L
  d$Score[low[1L]] <- 2L
  d$Score[high] <- 4L
  d$Score[high[1L]] <- 3L
  expect_warning(f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                method = "JML", rating_min = 1, rating_max = 4),
                 "Near-boundary")
  near <- f$boundary_audit$near_boundary
  expect_identical(near$Level, c("R01", "R02"))
  expect_identical(near$Endpoint, c("minimum", "maximum"))
  expect_identical(near$ExtremeCount, c(sum(d$Score[low] == 1L), sum(d$Score[high] == 4L)))
  expect_identical(f$readiness$local$summary$n_separated, 0L)

  changed <- unserialize(serialize(f, NULL))
  changed$encoding$weight[low[1L]] <- 0
  expect_identical(mfrmr:::.mfrm_near_boundary_elements(changed)$Level, "R02")
  local <- mfrmr:::.mfrm_readiness(changed)$local
  expect_identical(local$summary$isolated_elements, "Rater:R01")
  expect_identical(local$facets$Reason[local$facets$Level == "R01"], "extreme_only_scores")
})
