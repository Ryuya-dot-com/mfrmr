shifted_dff_data <- function() {
  d <- load_mfrmr_data("example_core")
  d$Form <- LETTERS[1L + as.integer(sub("P", "", d$Person)) %% 3L]
  i <- d$Rater == "R01" & d$Form == "A"
  d$Score[i] <- pmin(4L, d$Score[i] + 1L)
  d
}

# Each quadrature order needs the common fit and one fit per distinct split.
counted_dff <- function(fit, ..., splits) {
  single <- mfrmr:::mfrm_cpp_fast_fit_spec
  batch <- mfrmr:::mfrm_cpp_fast_batch_warm_list
  orders <- numeric()
  local_mocked_bindings(
    mfrm_cpp_fast_fit_spec = function(ds, ctrl_r) {
      orders <<- c(orders, ctrl_r$quad_points)
      single(ds, ctrl_r)
    },
    mfrm_cpp_fast_batch_warm_list = function(dataset_specs, ctrl_list, n_threads) {
      orders <<- c(orders, vapply(ctrl_list, `[[`, numeric(1), "quad_points"))
      batch(dataset_specs, ctrl_list, n_threads)
    },
    .package = "mfrmr"
  )
  result <- analyze_dff(fit, "Rater", "Form", ..., threads = 1L)
  if (is.null(result$quadrature_orders)) {
    expect_length(orders, 1L + splits)
  } else {
    expect_equal(sort(orders), rep(result$quadrature_orders, each = 1L + splits))
  }
  result
}

test_that("CML reuses two successive splits only within the selected group assignment", {
  d <- shifted_dff_data()
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  # Four single splits, three pairs containing R01 and two triples containing R01 and R04.
  run <- function(data) counted_dff(f, data = data, method = "cml_lrt", reference = "A",
                                    focal = "B", purify = TRUE, splits = 9L)
  ab <- run(d)
  ba <- run(transform(d, Form = c(A = "B", B = "A", C = "C")[Form]))
  expect_identical(ab$eligibility, ba$eligibility)
  expect_identical(ab$purification$split_elements, c("R01", "R04"))
  expect_gt(ab$table$Contrast[ab$table$Level == "R01"], 0)
  expect_equal(ba$table$Contrast, -ab$table$Contrast, tolerance = 1e-7)
  expect_equal(ba$table$pAdj, ab$table$pAdj, tolerance = 1e-7)

  # Fixing the same anchors tests only two levels, so only raw tests are comparable.
  fixed <- analyze_dff(f, "Rater", "Form", method = "cml_lrt", reference = "A",
                       focal = "B", anchor_levels = c("R02", "R03"))$table
  j <- match(fixed$Level, ab$table$Level)
  expect_equal(ab$table$Statistic[j], fixed$Statistic)
  expect_equal(ab$table$pAdj, stats::p.adjust(ab$table$pValue, "holm"))
  expect_true(all(ab$table$pAdj[j] > fixed$pAdj))
})

test_that("MML reuses both quadrature fits but renews group tests and holds", {
  d <- shifted_dff_data()
  # R04 has 13 people in C, so local covariance indices cannot stand in for data indices.
  omitted <- unique(d$Person[d$Form == "C"])[1:3]
  d <- d[!(d$Rater == "R04" & d$Person %in% omitted), ]
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  run <- function(...) counted_dff(f, method = "mml_lrt", ...)
  initial <- run(splits = 4L)
  updated <- run(purify = TRUE, splits = 7L)
  expect_identical(updated$purification$split_elements, "R01")
  a <- initial$table
  b <- updated$table
  expect_equal(b$Statistic[b$Level == "R01"], a$Statistic[a$Level == "R01"])
  expect_lt(a$SandwichPAdj[a$Level == "R04"], 0.05)
  expect_gt(b$SandwichPAdj[b$Level == "R04"], 0.05)
  expect_identical(b$SandwichFlagged, b$SandwichPAdj < 0.05)
  expect_equal(b$SandwichPAdj, stats::p.adjust(b$SandwichP, "holm"))
  expect_equal(b$SandwichDf2, ifelse(b$Level == "R04", 13, 16) - 2)
  pw <- updated$pairwise
  has_c <- pw$ReferenceGroup == "C" | pw$FocalGroup == "C"
  expect_equal(pw$SandwichDf, ifelse(pw$Level == "R04" & has_c, 13, 16) - 1)
  expect_equal(pw$pAdjGlobal, stats::p.adjust(pw$pValue, "holm"))

  held <- run(purify = TRUE, repeated = "withhold", splits = 4L)
  expect_false(held$purification$enabled)
  expect_identical(held$purification$reason, "repeated_person_level")
  expect_true(all(is.na(held$table$pAdj) & is.na(held$table$SandwichPAdj)))
  expect_true(all(is.na(held$pairwise$pAdjGlobal)))
  expect_identical(held$pairwise$Contrast, initial$pairwise$Contrast)
})

test_that("cycle detection cannot mistake a compound level name for two levels", {
  levels <- c("A", "B", "A\x1fB", "Other")
  tab <- data.frame(Level = levels, pValue = c(.001, .002, .7, .9),
                    Statistic = 4:1, Flagged = c(TRUE, TRUE, FALSE, FALSE))
  update <- mfrmr:::.mfrm_dff_next_purify_set
  step <- update(tab, "A", levels, c("3", "1"), 2L)
  expect_false(step$done)
  expect_identical(step$D_next, c("A", "B"))
  expect_true(update(tab, "A", levels, c("1,2", "1"), 2L)$done)
})
