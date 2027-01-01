# In repeated checks, compare plain atomic values before asking testthat to
# format a diff. Keep the original testthat comparison for every other case.
.plain_match <- function(x, y) {
  is.atomic(x) && is.null(attributes(x)) &&
    identical(x, y, num.eq = FALSE, single.NA = FALSE)
}

expect_exact <- function(object, expected) {
  if (!.plain_match(object, expected))
    return(testthat::expect_identical(object, expected,
      label = deparse1(substitute(object)), expected.label = deparse1(substitute(expected))))
  testthat::succeed("success")
  invisible(object)
}

expect_value <- function(object, expected) {
  if (!.plain_match(object, expected))
    return(testthat::expect_equal(object, expected,
      label = deparse1(substitute(object)), expected.label = deparse1(substitute(expected))))
  testthat::succeed("success")
  invisible(object)
}

expect_flag <- function(object, expected = TRUE) {
  stopifnot(identical(expected, TRUE) || identical(expected, FALSE))
  if (!identical(object, expected)) {
    compare <- if (expected) testthat::expect_true else testthat::expect_false
    return(compare(object, label = deparse1(substitute(object))))
  }
  testthat::succeed("success")
  invisible(object)
}
