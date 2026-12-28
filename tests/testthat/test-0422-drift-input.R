test_that("drift factors and predictions use the same ID labels as the calibration", {
  d <- load_mfrmr_data("example_core")
  d$Wave <- 1L + (as.integer(factor(d$Person)) + as.integer(factor(d$Criterion))) %% 3L
  padded <- transform(d, Rater = factor(paste0(Rater, " ")))
  prep <- function(x, ...) mfrmr:::.drift_prepare_input(
    x, "Person", "Rater", "Wave", "Score", facets = "Criterion", score_levels = 1:4, ...)
  clean <- prep(d)
  p <- prep(padded)
  # Do not pass an unmatched index into a native likelihood calculation.
  stopifnot(!anyNA(p$r))
  expect_identical(p$r, clean$r)
  expect_identical(p$data_hash, clean$data_hash)
  fit <- function(x) fit_mfrm_drift(x, "Person", "Rater", "Wave", "Score",
    facets = "Criterion", model = "RSM", score_levels = 1:4, drift_mode = "independent")
  f <- fit(padded)
  original <- fit(d)
  expect_identical(nobs(f), nobs(original))
  expect_equal(f$severity_table, original$severity_table)
  expect_equal(f$person_table, original$person_table)
  expect_true(f$checks$NumericalReady && f$checks$InformationPositive)

  ids <- c("Person", "Rater", "Wave", "Criterion")
  padded[ids] <- lapply(d[ids], function(v) {
    values <- paste0(" ", v, "\t")
    levels <- if (is.numeric(v)) sort(unique(values)) else unique(values)
    factor(values, levels = c("unused", levels))
  })
  expect_identical(prep(padded)$data_hash, clean$data_hash)
  expect_equal(predict(f, padded[1:9, ], type = "probabilities"),
               predict(original, d[1:9, ], type = "probabilities"))
  expect_equal(predict(f, ref_time = factor(" 2 "), ref_raters = " R01 "),
               predict(original, ref_time = 2, ref_raters = "R01"))
  expect_error(predict(f, ref_time = 1.5), "ref_time")
  expect_error(predict(f, ref_raters = character()), "ref_raters")
})

test_that("drift respects wave order, omissions and anchors after normalizing IDs", {
  d <- expand.grid(Person = 1:4, Rater = c(" B ", "A ", "B"),
                   Wave = c("post ", " pre"), Item = c(" x", "y "))
  d$Wave <- ordered(d$Wave, levels = c(" pre", "post "))
  d$Score <- d$Person %% 2L
  anc <- data.frame(Facet = c(" Rater", "Item "), Level = factor(c("B ", " x ")),
                    Anchor = c(-0.3, 0.2))
  prepare <- function(x, anchors = anc, ...) mfrmr:::.drift_prepare_input(
    x, "Person", "Rater", "Wave", "Score", facets = "Item", anchors = anchors, ...)
  z <- prepare(d)
  expect_identical(z$levels$time, c("pre", "post"))
  expect_identical(z$levels$rater, c("B", "A"))
  expect_identical(z$levels$rater[z$r], trimws(as.character(d$Rater)))
  expect_identical(z$levels$Item[z$facet_idx$Item], trimws(as.character(d$Item)))
  expect_equal(z$rater_anchor_val, c(-0.3, NA))
  expect_equal(z$facet_d0$Item, c(x = 0.2, y = 0))
  d$Rater <- factor(replace(as.character(d$Rater), 1L, "  "))
  expect_error(prepare(d), "incomplete row")
  expect_identical(prepare(d, missing = "omit")$data_hash, prepare(d[-1L, ])$data_hash)
  expect_error(prepare(d[-1L, ], transform(anc, Level = c(2^53, 1))), "Unsafe numeric ID")
  expect_error(prepare(d[-1L, ], cbind(anc, Level = anc$Level)), "duplicate names")
  expect_error(prepare(d[-1L, ], rbind(anc, data.frame(Facet = "Rater", Level = " B", Anchor = 0))),
               "Conflicting duplicate anchor")
})
