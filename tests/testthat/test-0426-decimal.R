test_that("unused steps report the declared grades for each level and pair", {
  d <- subset(load_mfrmr_data("example_core"), Person %in% sprintf("P%03d", 1:12))
  fit <- function(levels) {
    x <- d
    if (!is.null(levels)) x$Score <- levels[d$Score]
    f <- fit_mfrm(x, "Person", c("Rater","Criterion"), "Score", model = "PCM",
                  step_formula = ~ Rater + Criterion, rating_levels = levels)
    mfrm_step_thresholds(f)
  }
  base <- fit(NULL)
  unused <- function(z) subset(z$unused_categories, LevelA=="R02" & LevelB=="Accuracy")$Category
  expect_equal(unused(base), 4)
  for (levels in list(seq(1,2.5,.5), c(-1.25,-.125,.25,.75))) {
    z <- fit(levels)
    expect_equal(z$table$Estimate, base$table$Estimate)
    expect_identical(unused(z), levels[4])
    expect_identical(z$unused_categories$Category, levels[base$unused_categories$Category])
    expect_identical(z$table$From, levels[base$table$From])
    expect_identical(z$table$To, levels[base$table$To])
  }
})
