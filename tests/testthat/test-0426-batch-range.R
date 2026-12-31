test_that("recorded range errors stay with their replicate in either column order", {
  d <- load_mfrmr_data("example_core")
  y <- cbind(ok = d$Score, bad = replace(d$Score, 1L, 99L))
  batch <- function(mat, ...) suppressWarnings(mfrm_batch_fit(d, "Person", c("Rater", "Criterion"),
    "Score", score_matrix = mat, method = "JML", on_error = "record", return_fits = FALSE, ...))
  ref <- batch(y[, 1, drop = FALSE])
  expect_true(is.finite(ref$LogLik))
  for (x in list(batch(y), batch(y[, 2:1]), batch(y, rating_min = 1))) {
    bad <- x$ReplicateID == "bad"
    expect_equal(x$LogLik[!bad], ref$LogLik)
    expect_equal(x$RetainedRows[!bad], nrow(d))
    expect_identical(x$FailedStage[bad], "input")
    expect_match(x$Error[bad], "99.*first input row 1")
  }
  declared <- batch(y, rating_min = 1, rating_max = 4)
  expect_equal(declared$LogLik[1], ref$LogLik)
  expect_identical(declared$FailedStage[2], "input")
  recoded <- batch(y, missing_codes = 99)
  expect_equal(recoded$RetainedRows, c(nrow(d), nrow(d) - 1))
  expect_true(all(is.finite(recoded$LogLik)))
  constant <- batch(cbind(y, endpoint = 1, isolated = 99))
  expect_equal(constant$LogLik[1], ref$LogLik)
  expect_identical(constant$FailedStage, c(NA_character_, "input", NA_character_, "input"))
  shared <- batch(cbind(a = d$Score, b = d$Score + 90))
  expect_true(all(shared$FailedStage == "input"))
  expect_true(all(grepl("shared score range", shared$Error)))
  rownames(y) <- rev(rownames(d))
  expect_error(batch(y), "row names")
})
