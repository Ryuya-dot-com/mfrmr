test_that("numeric IDs survive import types, display settings and stored calibrations", {
  local_options <- options(scipen = 0, OutDec = ".")
  on.exit(options(local_options), add = TRUE)
  obs <- data.frame(Person = as.double(100000:100002), Score = 1:3)
  ref <- data.frame(Person = 100000:100002, Score = c(3, 2, 3))
  direct <- mean(obs$Score == ref$Score[match(obs$Person, ref$Person)])
  d <- load_mfrmr_data("example_core")
  d$Person <- 99999L + match(d$Person, unique(d$Person))
  ids <- c("Person", "Rater", "Criterion")
  x <- transform(d, Person = as.double(Person))
  f <- fit_mfrm(x, "Person", ids[-1], "Score", rating_records = list(plan = d[ids]))
  expect_equal(nrow(f$person_intervals$missing_cells), 0L)
  expect_equal(nrow(f$person_intervals$unexpected_cells), 0L)
  f <- unserialize(serialize(f, NULL))
  expected <- fitted(f)[1]
  for (s in c(0, 999, -9)) {
    options(scipen = s, OutDec = if (s == 0) "." else ",")
    tab <- interrater_agreement(obs, reference = ref, categories = 1:3)$table
    expect_equal(tab$Compared, 3)
    expect_equal(tab$Exact, direct)
    expect_equal(tab$Harsher, 1)
    expect_equal(predict(f, d[1, ]), expected)
    expect_equal(predict(f, x[1, ]), expected)
  }
  old <- f
  old$encoding$id_labels_checked <- TRUE
  old$encoding$retained_data$Person <- x$Person
  expect_equal(predict(old, d[1, ]), expected)
  old$encoding$person_levels[1L] <- "1e+05"
  expect_error(predict(old, d[1, ]), "Saved numeric IDs.*Person.*Refit")
  expect_error(mfrm_calibration_bundle(old,"fixed"), "Saved numeric IDs")
  text <- data.frame(Person = c("01","1"), Score = 1:2)
  expect_equal(interrater_agreement(text, reference = text[2:1, ], categories = 1:2)$table$Matches, 2)
  expect_error(interrater_agreement(transform(obs, Person = c(0,1,2^53)),
                                     reference = ref, categories = 1:3), "Unsafe numeric ID")
})

test_that("fixed scoring never guesses between two aliases for a missing fitted role", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(transform(d, Final = Score, ID = Person), "ID", c("Rater","Criterion"), "Final")
  x <- transform(subset(d, Person == "P001"), ID = Person, Final = 4L, Score = 1L, score = 4L)
  score_fixed <- function(y) predict(f, y, type = "wle")
  intended <- score_fixed(x)
  expect_gt(intended$Estimate, 0)
  expect_error(score_fixed(subset(x, select = -Final)), "Final.*Ambiguous.*Score.*score")
  expect_error(score_fixed(transform(subset(x, select = -ID), person = "other")), "ID.*Ambiguous")
  expect_message(aliased <- score_fixed(subset(x, select = -c(Final, Score, ID))), "Person.*ID.*score.*Final")
  expect_equal(aliased, intended)
  expect_error(score_mfrm_bundle(mfrm_calibration_bundle(f,"scores"), subset(x,select = -Final)), "Final")
})

test_that("custom missing codes can be scoped to the score throughout analysis and rescoring", {
  d <- load_mfrmr_data("example_core")
  d$Rater[d$Rater == "R04"] <- "99"
  d$Score[1L] <- 99L
  fc <- c("Rater", "Criterion")
  codes <- list(score = c(99L, 999L))
  expect_warning(w <- mfrm_analysis(d, "Person", fc, "Score", rating_min=1, rating_max=4,
                                     missing_codes=codes), "Omitted 1 ")
  f <- w$fit
  expect_equal(f$n_obs, nrow(d) - 1L)
  expect_true("99" %in% f$encoding$facet_levels$Rater)
  expected <- d
  expected$Score[1L] <- NA
  expect_warning(control <- fit_mfrm(expected,"Person",fc,"Score"), "Omitted 1 ")
  expect_equal(f$loglik, control$loglik)
  expect_equal(predict(f,d,type="wle"),predict(f,expected,type="wle"))
  expect_equal(predict(mfrm_calibration_bundle(f,"fixed"),d), predict(f,d,type="wle"))
  expect_warning(a <- describe_mfrm_data(d,"Person",fc,"Score",missing_codes=99),
                 "remove IDs.*Rater.*99.*192 rows.*list")
  expect_equal(a$missing_recoding$Replaced[a$missing_recoding$Column == "Rater"],192)
  expect_error(fit_mfrm(d,"Person",fc,"Score",missing_codes=list(scores=99)), "score-only")
})

test_that("a declared grade cannot be recoded as missing by changing the scale syntax", {
  d <- transform(load_mfrmr_data("example_core"), Score = Score - 1L)
  fc <- c("Rater","Criterion")
  for (fn in list(describe_mfrm_data, fit_mfrm, mfrm_analysis)) {
    expect_error(fn(d,"Person",fc,"Score",rating_min=0,rating_max=3,missing_codes=0), "overlaps")
    expect_error(fn(d,"Person",fc,"Score",rating_levels=0:3,missing_codes=list(score="0.0")), "overlaps")
  }
  for (endpoint in list(list(rating_min = 0), list(rating_max = 3))) {
    args <- c(list(d, "Person", fc, "Score"), endpoint)
    expect_error(do.call(fit_mfrm, c(args, list(missing_codes = list(score = 1)))), "overlaps")
    ok <- do.call(fit_mfrm, c(args, list(missing_codes = list(score = 99))))
    expect_equal(ok$n_obs, nrow(d))
  }
  expect_error(mfrm_batch_fit(list(d),"Person",fc,"Score",rating_min=0,rating_max=3,
                              missing_codes=list(score=c(-9,2))), "overlaps")
  expect_error(fit_mfrm(d,"Person",fc,"Score",rating_min=-1,rating_max=3,missing_codes=TRUE), "overlaps")
  ok <- fit_mfrm(d,"Person",fc,"Score",rating_min=0,rating_max=3,missing_codes=list(score=-1))
  expect_equal(ok$n_obs, nrow(d))
  expect_equal(sum(ok$encoding$score0 == 0L),sum(d$Score==0L))
})

test_that("rounding tolerance and per-ladder bounds also protect real grades", {
  d <- transform(load_mfrmr_data("example_core"), Score = Score - 1L)
  fit <- function(x, ...) fit_mfrm(x, "Person", c("Rater","Criterion"), "Score", ...)
  common <- data.frame(Level = "Common", Min = 0L, Max = 3L)
  ladders <- data.frame(Level = unique(d$Criterion), Min = 0L, Max = 3L)
  expect_error(fit(d, category_support = common, missing_codes = list(score = 0)), "overlaps category_support")
  expect_error(fit(d, model = "PCM", step_facet = "Criterion", category_support = ladders,
                   missing_codes = 0), "overlaps category_support")
  expect_equal(fit(d, category_support = common, missing_codes = list(score = -1))$n_obs, nrow(d))
  expect_error(fit(d, rating_min = 0, rating_max = 3, missing_codes = 1 + 1e-10), "overlaps")
  g <- seq(0.1, by = 0.3, length.out = 4L)
  x <- transform(d, Score = g[Score + 1L])
  x$Score[x$Rater == "R04"] <- round(x$Score[x$Rater == "R04"], 1)
  expect_error(fit(x, rating_levels = g, missing_codes = list(score = 1)), "overlaps rating_levels")
  # Category indices are not grades on a decimal scale.
  bounds <- transform(common, Min = g[1], Max = g[4])
  expect_equal(fit(x, rating_levels = g, category_support = bounds,
                   missing_codes = list(score = 0))$n_obs, nrow(d))
})
