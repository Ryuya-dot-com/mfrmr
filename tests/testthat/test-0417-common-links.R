common_ratings <- function() {
  data.frame(Clip = rep(c("a", "b", "c", "d", "e", "f"), c(4, 4, 2, 2, 2, 2)),
             Judge = rep(LETTERS[1:4], 4), Score = c(1, 2, 0, 1, 2, 0, 1, 2,
                                                    1, 0, 2, 1, 0, 1, 1, 2))
}

common_check <- function(d) {
  check_mfrm_connectivity(d, "Clip", "Judge", "Score", rater_facet = "Judge",
                          keep_graph = TRUE, design_rank = TRUE)
}

test_that("joint removal reveals a split hidden by every single-unit check", {
  d <- common_ratings()
  g <- common_check(d)
  s <- summary(g)
  expect_length(s$bridges, 0L)
  expect_true(s$design_rank$full_rank)
  expect_equal(s$pair_counts, data.frame(Unit = "person", Direct = 6, Possible = 6))
  expect_identical(s$without_common, list(n_common = 2L, n_remaining = 4L,
    n_components = 2L, membership = c(A = 1L, B = 1L, C = 2L, D = 2L)))
  expect_identical(s$without_common, g$rater_linkage$without_common)
  expect_identical(s$without_common, summary(common_check(d[16:1, ]))$without_common)
  expect_output(print(g), "Removing all 2 common")
  expect_output(print(s), "Pairs sharing at least one person: 6 of 6")
  expect_match(plot(g, "components")$labels$caption, "Removing all 2 common")
  notes <- mfrmr:::.tidymfrm_linkage_notes(list(connectivity = g))
  expect_true(any(grepl("Removing all 2 common", notes)))
  # Exchange two assignments, preserving the number of ratings per clip and judge.
  d$Judge[c(10, 12)] <- d$Judge[c(12, 10)]
  other <- common_check(d)
  expect_equal(summary(other)$without_common$n_components, 1L)
  expect_false(any(grepl("Removing all", capture.output(print(other)))))
})

test_that("shared scripts need not be the same recordings", {
  d <- common_ratings()
  d$Audio <- ifelse(d$Judge %in% c("A", "B"), "first", "second")
  g <- check_mfrm_connectivity(d, "Clip", "Judge", "Score", response_id = "Audio")
  expect_equal(summary(g)$pair_counts$Direct, 6)
  s <- summary(g, "response")
  expect_equal(s$pair_counts, data.frame(Unit = "response", Direct = 2, Possible = 6))
  expect_null(s$without_common)
  expect_false(any(grepl("Removing all", plot(g, "components", unit = "response")$labels$caption)))
  d$Audio <- "only"
  h <- check_mfrm_connectivity(d, "Clip", "Judge", "Score", response_id = "Audio")
  expect_identical(summary(h, "response")$without_common, summary(g)$without_common)
  expect_match(plot(h, "components", unit = "response")$labels$caption, "common response")
})

test_that("raters who lose all ratings stay in the denominator", {
  d <- common_ratings()
  s <- summary(common_check(d[1:10, ]))$without_common
  expect_identical(s$membership, c(A = 1L, B = 1L, C = NA_integer_, D = NA_integer_))
  expect_equal(s$n_components, 1L)
  all_common <- common_check(d[1:8, ])
  z <- summary(all_common)$without_common
  expect_equal(z$n_components, 0L)
  expect_true(all(is.na(z$membership)) && length(z$membership) == 4L)
  expect_false(any(grepl("Removing all", capture.output(print(all_common)))))
  expect_null(summary(common_check(d[9:16, ]))$without_common)
  expect_null(mfrmr:::.mfrm_without_common(data.frame(Person = "a", Rater = "X")))
})

test_that("a saved workflow recovers the removal check from the fitted rows", {
  d <- common_ratings()
  f <- fit_mfrm(d, "Clip", "Judge", "Score", method = "JML")
  w <- mfrm_workflow(d, "Clip", "Judge", "Score", rater_facet = "Judge", fit = f)
  old <- w
  old$connectivity$rater_linkage$without_common <- NULL
  now <- mfrmr:::.tidymfrm_refresh(old)
  expect_identical(now$connectivity$rater_linkage, w$connectivity$rater_linkage)
  expect_output(print(now), "Removing all 2 common")
  expect_match(render_mfrm_report(now, include_rater_cards = FALSE), "Removing all 2 common")
})
