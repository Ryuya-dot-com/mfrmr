descriptive_viewer <- new.env(parent = baseenv())
sys.source(system.file("viewer", "descriptives.R", package = "mfrmr", mustWork = TRUE),
           descriptive_viewer)

test_that("viewer summaries use retained ratings and the original decimal rubric", {
  d <- data.frame("Unit ID" = c("001", "001", "01", "01"),
                  "Judge ID" = c("001", "001", "001", "01"),
                  "Task #" = c("a", "b", "a", "b"),
                  "Raw points" = c(0.25, 0.25, 1.5, 4), check.names = FALSE)
  grades <- c(0, 0.25, 1, 1.5, 4, 5)
  describe <- descriptive_viewer$viewer_descriptives
  z <- describe(d, "Unit ID", c("Judge ID", "Task #"), "Raw points", grades)
  expect_equal(z$overall, data.frame(
    Ratings = 4L, Units = 2L, Mean = 1.5, SD = sqrt(3.125),
    Min = 0.25, Q1 = 0.25, Median = 0.875, Q3 = 2.125, Max = 4
  ))
  expect_equal(z$frequencies, data.frame(
    Score = grades, Ratings = c(0, 2, 0, 1, 1, 0), Percent = c(0, 50, 0, 25, 25, 0)
  ))
  tab <- z$by_facet
  expect_equal(nrow(tab), 4L)
  judges <- tab[tab$Facet == "Judge ID", ]
  expect_setequal(judges$Level, c("001", "01"))
  first <- judges[judges$Level == "001", ]
  expect_equal(c(first$Ratings, first$Units, first$Mean, first$SD), c(3, 2, 2 / 3, sqrt(25 / 48)))
  expect_identical(judges$SD[judges$Level == "01"], NA_real_)
  expect_equal(tab$Mean[tab$Facet == "Task #"], c(0.875, 2.125))

  replay <- eval(parse(text = deparse(describe)), new.env(parent = baseenv()))
  expect_identical(replay(d, "Unit ID", c("Judge ID", "Task #"), "Raw points", grades), z)
})

test_that("single ratings and many levels retain unit counts without undefined percentages", {
  describe <- descriptive_viewer$viewer_descriptives
  d <- data.frame(id = 1L, judge = sprintf("%04d", 1:1000), points = 2L)
  single <- describe(d[1, ], "id", "judge", "points", 1:3)
  expect_equal(single$overall, data.frame(
    Ratings = 1L, Units = 1L, Mean = 2, SD = NA_real_,
    Min = 2, Q1 = 2, Median = 2, Q3 = 2, Max = 2
  ))
  expect_identical(single$frequencies$Percent, c(0, 100, 0))
  many <- describe(d, "id", "judge", "points", 1:3)
  expect_equal(many$overall$SD, 0)
  expect_setequal(many$by_facet$Level, d$judge)
  expect_true(all(many$by_facet$Units == 1L & many$by_facet$Ratings == 1L))
  expect_identical(many$by_facet$SD, rep(NA_real_, nrow(d)))
  expect_error(describe(d[0, ], "id", "judge", "points", 1:3), "No ratings")
  expect_error(describe(d, "id", "judge", "points", c(1, 3)), "outside")
})
