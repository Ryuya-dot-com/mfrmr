pair_template <- function() {
  person <- rep(1:8, each = 2)
  pair <- ceiling(person / 2)
  talk <- rep(c(FALSE, TRUE), 8)
  data.frame(RatingID = sprintf("B%02d", 1:16), Person = person, Group = pair,
             Activity = ifelse(talk, paste0("Pair", pair), paste0("Solo", person)),
             Task = c("individual", "shared"), Criterion = c("S", "G"),
             Rater = ifelse(talk | person %% 2 == 0, pair %% 4 + 1, pair))
}

test_that("pair schedules use standard methods before and after scoring", {
  plan <- pair_template()
  pre <- check_mfrm_connectivity(pair_plan = plan)
  expect_s3_class(pre, "mfrm_pair_design")
  expect_equal(as.data.frame(pre)$Identifiable, c(28, 28, 6, 6))
  expect_null(pre$observed)
  expect_equal(summary(pre)$tasks$Ratings, c(8, 8))
  expect_output(print(pre), "Scheduled ratings 16")
  d <- transform(plan, Score = 1:16 %% 3)[-c(1, 3), ]
  x <- check_mfrm_connectivity(d, pair_plan = plan, rating_min = 0, rating_max = 2)
  expect_identical(x$planned, pre$planned)
  grades <- c(.25, .5, 4)
  graded <- check_mfrm_connectivity(transform(d, Score = grades[Score + 1L]),
                                    pair_plan = plan, rating_levels = grades)
  expect_identical(graded$observed$comparisons, x$observed$comparisons)
  expect_equal(graded$observed$categories$Score, grades[x$observed$categories$Score + 1L])
  expect_identical(graded$observed$categories$Ratings, x$observed$categories$Ratings)
  expect_output(print(x), "Missing records 2")
  expect_true(any(grepl("no member rated on both tasks", x$review)))
  expect_false(any(grepl("which raters", x$review)))
  expect_output(print(summary(x)), "Observed")
  expect_identical(summary(x)$comparisons, as.data.frame(x))
  expect_equal(as.data.frame(x)$Identifiable, c(28, 28, 6, 6, 16, 28, 3, 6))
  rows <- as.data.frame(x, component = "records")
  expect_equal(rows$RatingID[rows$Status == "missing_record"], c("B01", "B03"))
  people <- as.data.frame(x, component = "persons")
  expect_equal(length(unique(people$IndividualBlock[people$Stage == "Observed"])), 2)
  expect_equal(nrow(as.data.frame(x, component = "pairs")), 8)
  expect_equal(nrow(as.data.frame(x, component = "raters")), 8)
  z <- unserialize(serialize(x, NULL))
  expect_identical(summary(z), summary(x))
  expect_identical(as.data.frame(z, component = "records"), rows)
  expect_error(as.data.frame(x, componant = "persons"), class = "mfrm_unused_argument")
  expect_error(summary(x, unit = "response"), class = "mfrm_unused_argument")
  expect_error(plot(x, types = "person"), class = "mfrm_unused_argument")
  g <- plot(x)
  expect_equal(g$data$Percent[5:8], 100 * c(16/28, 1, .5, 1))
  expect_equal(ggplot2::ggplot_build(g)$data[[2]]$label, g$data$Label)
})

test_that("rating bounds and role names are explicit, substitutions keep the original denominator visible", {
  plan <- pair_template()
  names(plan)[c(2, 7)] <- c("Candidate", "Judge")
  d <- transform(plan, Points = 1:16 %% 8 + 1)
  d$Judge[1] <- 5
  d$Points[7] <- NA
  x <- check_mfrm_connectivity(d, "Candidate", c("Judge", "Criterion"), "Points",
                               rater_facet = "Judge", rating_min = 1, rating_max = 9, pair_plan = plan)
  expect_equal(x$rating_min, 1)
  expect_equal(x$rating_max, 9)
  expect_equal(range(x$observed$categories$Score), c(1, 8))
  expect_equal(as.data.frame(x)$Total[c(4, 8)], c(6, 10))
  expect_equal(which(x$records$Reassigned), 1L)
  expect_equal(x$records$Status[7], "missing_score")
  expect_output(print(x), "Blank scores 1 .* Rater changes 1")
  expect_true(any(grepl("actual rater", x$review)))
})

test_that("pair checks reject incompatible options, accidental score loss and unsafe labels", {
  p <- pair_template()
  d <- transform(p, Score = 1)
  expect_error(check_mfrm_connectivity(d, pair_plan = p), "rating_min.*rating_max")
  expect_error(check_mfrm_connectivity(d, pair_plan = p, rating_max = 5), "rating_min")
  expect_error(check_mfrm_connectivity(pair_plan = d), "contains scores")
  expect_error(check_mfrm_connectivity(d, pair_plan = p, anchors = 1), "anchors")
  expect_error(check_mfrm_connectivity(d, pair_plan = p, model = "GPCM"), "model")
  expect_error(check_mfrm_connectivity(d, pair_plan = p, facets = "Group", rating_min = 0, rating_max = 2), "Criterion")
  expect_error(check_mfrm_connectivity(pair_plan = p, person = "RatingID"), "own column")
  expect_error(check_mfrm_connectivity(d, pair_plan = p, rating_min = 2, rating_max = 1), "greater")
  expect_error(check_mfrm_connectivity(d, pair_plan = p, rating_min = 2, rating_max = 4), "B01")
  expect_error(check_mfrm_connectivity(pair_plan = p, rating_max = Sys.Date()), "rating_max")
  expect_error(check_mfrm_connectivity(pair_plan = transform(p, Person = Person + 2^53)), "Unsafe numeric")
  expect_error(check_mfrm_connectivity(transform(p, Score = Sys.Date()), pair_plan = p, rating_min = 0, rating_max = 2),
               "numeric Score")
  expect_error(check_mfrm_connectivity(p, pair_plan = p, rating_min = 0, rating_max = 2), "Missing columns")
  one <- subset(p, Group == 1)
  z <- check_mfrm_connectivity(pair_plan = one)
  expect_null(z$rating_min)
  expect_equal(plot(z)$data$Label[3], "No contrasts")
  expect_true(is.na(plot(z)$data$Percent[3]))
})

test_that("standard connectivity output stays unchanged when pair_plan is absent", {
  d <- transform(pair_template(), Score = 1:16 %% 3)
  facets <- c("Rater", "Criterion")
  a <- check_mfrm_connectivity(d, "Person", facets, "Score")
  b <- check_mfrm_connectivity(d, "Person", facets, "Score", pair_plan = NULL)
  expect_identical(a, b)
  expect_false(inherits(a, "mfrm_pair_design"))
  expect_s3_class(check_mfrm_connectivity(d, "Person", facets, "Score",
                                         design_rank = TRUE), "mfrm_connectivity")
})

test_that("a scheduled switch can separate severity despite full assignment rank", {
  p <- pair_template()[1:8, ]
  p$Rater <- c("A", "B", "B", "A", "B", "B", "A", "A")
  d <- transform(p, Score = c(2, 1, 2, 3, 1, 2, 3, 2))
  check <- function(data, plan = p, upper = 3L)
    check_mfrm_connectivity(data, pair_plan = plan, rating_min = 1, rating_max = upper)
  x <- check(d)
  expect_false(any(x$records$Reassigned))
  expect_equal(x$observed$locations$rank, x$observed$locations$columns)
  tab <- as.data.frame(x, component = "rotation")
  expect_identical(summary(x)$rotation, tab)
  expect_equal(tab$SwitchedPairs, c(1, 1))
  expect_equal(tab$SharedPersons, c(2, 2))
  expect_equal(tab$Separation, c("Schedule only", "Detected"))
  expect_equal(as.data.frame(x, component = "pairs")$Switched, rep(c(TRUE, FALSE), 2))
  expect_output(print(x), "Withhold the severity comparison")
  expect_output(print(summary(x)), "Check how raters were assigned")
  expect_match(plot(x)$labels$caption, "Separation")
  expect_equal(plot(x)$data$Label[c(4, 8)], c("1 / 1", "1 / 1*"))
  expect_identical(summary(unserialize(serialize(x, NULL))), summary(x))
  expect_identical(summary(check(d[8:1, ]))$rotation, tab)
  relabel <- function(z) transform(z, Rater = ifelse(Rater == "A", "Z", "A"))[c(3,5,2,7,1,4,8,6), ]
  expect_identical(summary(check(relabel(d), relabel(p)))$rotation, tab)
  expect_equal(check(d, upper = 4L)$observed$rotation$Separation, "Pattern absent")
  d$Score[2] <- 2
  expect_null(plot(check(d))$labels$caption)
  # Old saved results lack rotation details. Keep their original tables readable.
  x$planned$rotation <- x$observed$rotation <- NULL
  x$planned$groups$Switched <- x$observed$groups$Switched <- NULL
  expect_null(summary(x)$rotation)
  expect_equal(nrow(as.data.frame(x, component = "pairs")), 4)
  expect_error(as.data.frame(x, component = "rotation"), "Rerun")
})

test_that("the endpoint direction must agree by actual rater across all switched pairs", {
  p <- pair_template()[1:8, ]
  p$Rater <- c("A", "A", "B", "B", "B", "B", "A", "A")
  d <- transform(p, Score = 1)
  check <- function(z) check_mfrm_connectivity(z, pair_plan = p, rating_min = 0, rating_max = 2)
  expect_equal(check(d)$observed$rotation$Separation, "No swaps")
  d$Rater[c(2,4,6,8)] <- c("B","A","A","B")
  d$Score[c(2,4,6,8)] <- c(0,2,2,0)
  x <- check(d)
  expect_equal(sum(x$records$Reassigned), 4)
  expect_equal(summary(x)$rotation$SwitchedPairs, c(0, 2))
  expect_equal(summary(x)$rotation$SharedPersons, c(0, 4))
  expect_equal(x$observed$rotation$Separation, "Detected")
  d$Score[c(6,8)] <- c(0,2)
  expect_equal(check(d)$observed$rotation$Separation, "Pattern absent")
  d$Rater[6] <- "C"
  expect_equal(check(d)$observed$rotation$Separation, "Not checked")
  d$Score[6] <- NA
  y <- check(d)
  expect_equal(y$observed$rotation$ClassifiablePairs, 1)
  expect_equal(y$observed$rotation$SharedPersons, 3)
  expect_equal(y$observed$rotation$Separation, "Not checked")
  expect_equal(y$observed$groups$Switched, c(TRUE, NA))
  expect_identical(check(d[-6, ])$observed$rotation, y$observed$rotation)
  expect_equal(check(d[FALSE, ])$observed$rotation$SharedPersons, 0)
  p$Expected <- seq_len(nrow(p)) != 6
  expect_equal(check(d)$planned$rotation$ClassifiablePairs, 1)
})

test_that("multiple scores per task do not manufacture reciprocal switches", {
  p <- pair_template()[1:4, ]
  p$Rater <- c("A","B","B","A")
  p <- rbind(p, transform(p[1, ], RatingID = "extra", Rater = "B"))
  x <- check_mfrm_connectivity(transform(p, Score = 1), pair_plan = p, rating_min = 0, rating_max = 2)
  expect_equal(x$observed$rotation$SharedPersons, 2)
  expect_equal(x$observed$rotation$SwitchedPairs, 0)
  expect_true(is.na(x$observed$groups$Switched))
  expect_equal(x$observed$rotation$Separation, "Not checked")
})

test_that("explicit rating_min prevents silent separation miss on 1-5 rubrics", {
  p <- pair_template()[1:8, ]
  p$Rater <- c("A", "B", "B", "A", "B", "B", "A", "A")
  d <- transform(p, Score = c(2, 1, 2, 5, 1, 2, 5, 2))
  expect_error(check_mfrm_connectivity(d, pair_plan = p, rating_max = 5), "rating_min")
  x <- check_mfrm_connectivity(d, pair_plan = p, rating_min = 1, rating_max = 5)
  expect_equal(x$observed$rotation$Separation, "Detected")
})
