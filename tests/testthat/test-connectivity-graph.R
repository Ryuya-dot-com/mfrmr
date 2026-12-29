graph_ratings <- function() {
  rows <- data.frame(Student = c("s1", "s1", "s2", "s2", "s3"),
    Judge = c("A", "B", "B", "C", "C"), Script = c("1", "1", "1", "2", "1"),
    Score = c(0, 1, 2, 1, 0), Notes = "private")
  rbind(transform(rows, Task = "content"), transform(rows, Task = "style"))
}

graph_check <- function(d = graph_ratings(), ...) {
  check_mfrm_connectivity(d, "Student", c("Judge", "Task"), "Score",
                          rater_facet = "Judge", ...)
}

test_that("plain calls and spectral diagnostics remain independent of graph retention", {
  plain <- graph_check()
  expect_false(is.object(plain))
  expect_null(plain$graph)
  g <- graph_check(keep_graph = TRUE)
  expect_s3_class(g, "mfrm_connectivity")
  expect_identical(unclass(g)[names(plain)], plain)
  expect_null(g$rater_linkage$robustness)
  expect_named(g$graph$data, c("Student", "Judge", "Task"))
  expect_output(print(g), "Ratings: 10")
  network <- graph_check(network = TRUE)
  expect_false(is.object(network))
  expect_gt(network$rater_linkage$robustness$overview$FiedlerValue, 0)
  both <- graph_check(network = TRUE, response_id = "Script")
  expect_identical(unclass(both)[names(network)], network)
  expect_identical(summary(both), summary(g))
  expect_error(plot(g, unit = "response"), "response_id")
})

test_that("switching the unit preserves indirect links and separates different scripts", {
  g <- graph_check(response_id = "Script")
  expect_output(print(g), "Person-rater components: 1")
  expect_output(print(g), "Response-rater components: 2")
  expect_output(print(g), "No shared responses link these groups")
  linked <- graph_check(response_id = "Student")
  expect_output(print(linked), "assumes one performance per person")
  expect_false(any(grepl("assumes one performance", capture.output(print(g)))))
  expect_output(print(linked), "Response-rater components: 1")
  expect_false(any(grepl("No shared responses", capture.output(print(linked)))))
  persons <- summary(g)
  scripts <- summary(g, unit = "response")
  expect_identical(persons$model, scripts$model)
  expect_equal(persons$model$AllFacetSubsets, 1)
  expect_equal(persons$components$Units, 3)
  expect_equal(persons$components$Assignments, 5)
  # Removing s1 drops A entirely. Only s2 splits the raters still observed.
  expect_identical(persons$bridges, "s2")
  expect_identical(persons$bridges, g$rater_linkage$bridge_persons)
  expect_equal(persons$shared, data.frame(RaterA = c("A", "B"), RaterB = c("B", "C"), Shared = 1L))
  expect_equal(scripts$components$Units, c(2, 2))
  expect_equal(scripts$components$Raters, c(2, 1))
  expect_equal(scripts$components$Assignments, c(3, 2))
  expect_identical(scripts$bridges, NA_character_)
  expect_equal(scripts$shared, data.frame(RaterA = "A", RaterB = "B", Shared = 1L))
  expect_equal(nrow(plot(g, "assignment", unit = "response")$data), 7L)
  expect_equal(sum(plot(g, "components")$data$Bridge), 1L)
  expect_equal(nrow(plot(g, "raters", unit = "response")$data), 3L)
  expect_equal(nrow(plot(g, "facets", facets = c("Task", "Judge"))$layers[[1]]$data), 6L)
  expect_equal(nrow(plot(g, "facets", facets = c("Judge", "Student"), unit = "response")$data), 7L)
  d <- graph_ratings()
  d$Script[d$Student == "s2"] <- "1"
  d <- rbind(d, transform(d[1L, ], Student = "s4"))
  same <- summary(graph_check(d, response_id = "Script"), unit = "response")
  expect_setequal(same$bridges, c("s1 / 1", "s2 / 1"))
})

test_that("only retained rows determine the graph, including response ID availability", {
  d <- graph_ratings()
  d$Script[2L] <- " 1 "
  g <- graph_check(d, response_id = "Script")
  expect_equal(summary(g, "response")$shared$Shared, 1L)
  missing <- transform(d[1, ], Judge = "D", Script = NA_character_, Score = NA_real_)
  expect_warning(with_na <- graph_check(rbind(d, missing), response_id = "Script"), "Omitted 1")
  expect_identical(with_na$graph, g$graph)
  expect_warning(repeated <- graph_check(rbind(d, d[1, ]), response_id = "Script"), "Repeated")
  expect_identical(summary(repeated, "response")$shared, summary(g, "response")$shared)
  for (bad in c(NA_character_, "  ")) {
    d$Script[2L] <- bad
    partial <- graph_check(d, response_id = "Script")
    expect_output(print(partial), "Complete missing response IDs")
    expect_identical(summary(partial), summary(g))
    expect_error(summary(partial, unit = "response"), "missing response ID")
    expect_error(plot(partial, unit = "response"), "missing response ID")
  }
})

test_that("ID punctuation and identical labels on opposite sides do not merge nodes", {
  skip_on_cran()
  d <- data.frame(Student = c("A / B", "A"), Script = c("C", "B / C"), Judge = c("A", "B"),
                  Task = "T", Score = 0:1)
  g <- graph_check(d, response_id = "Script")
  expect_equal(nrow(summary(g, "response")$shared), 0L)
  expect_equal(nrow(summary(g, "response")$components), 2L)
  expect_equal(nrow(plot(g)$data), 4L)
  expect_no_error(ggplot2::ggplotGrob(plot(g, "raters", unit = "response")))
  d$Judge <- "A"
  one <- graph_check(d, response_id = "Script")
  expect_equal(nrow(summary(one)$shared), 0L)
  expect_no_error(ggplot2::ggplotGrob(plot(one, "raters")))
})

test_that("facet views work without a rater and reject ambiguous requests", {
  d <- graph_ratings()
  d <- d[!duplicated(d[c("Student", "Task")]), ]
  d$Score <- rep(0:2, length.out = nrow(d))
  g <- check_mfrm_connectivity(d, "Student", "Task", "Score", keep_graph = TRUE,
                               rater_facet = NULL)
  expect_null(g$rater_linkage)
  no_rater <- check_mfrm_connectivity(d, "Student", "Task", "Score", response_id = "Script")
  expect_output(print(no_rater), "Specify rater_facet")
  expect_equal(summary(g)$model$Ratings, 6L)
  expect_error(plot(g), "rater_facet")
  expect_s3_class(plot(g, "facets", facets = c("Student", "Task")), "ggplot")
  expect_error(plot(g, facets = c("Student", "Task")), "facets")
  expect_error(plot(g, "facets"), "facets")
  expect_error(plot(g, "facets", facets = c("Task", "Task")), "distinct")
  expect_error(plot(g, "facets", facets = c("Student", "Unknown")), "distinct")
  expect_error(graph_check(keep_graph = 1), "keep_graph")
  expect_error(graph_check(keep_graph = FALSE, response_id = "Script"), "keep_graph")
  for (id in list(c("Task", "Script"), "Judge", "Score", "Missing", NA_character_))
    expect_error(graph_check(response_id = id), "response_id")
  expect_error(plot(graph_check(response_id = "Script"), "facets", unit = "response",
                    facets = c("Judge", "Task")), "person column")
})

test_that("all network views render with an editable ggplot and optional labels", {
  g <- graph_check(response_id = "Script")
  for (type in c("assignment", "raters", "components", "facets")) {
    p <- plot(g, type, unit = "response", facets = if (type == "facets") c("Student", "Task"),
              labels = FALSE, palette = "monochrome")
    expect_s3_class(p, "ggplot")
    expect_false(any(p$data$Show))
    if (type == "assignment" || mfrmr_full_regression()) {
      expect_no_error(ggplot2::ggplotGrob(p))
    }
  }
  expect_error(plot(g, labels = "all"), "labels")
  expect_error(plot(g, base_size = 0), "base_size")
})

test_that("optional interactive rater network describes shared responses", {
  skip_if_not_installed("plotly")
  g <- graph_check(response_id = "Script")
  w <- plot(g, "raters", unit = "response", interactive = TRUE)
  expect_s3_class(w, "plotly")
  hover <- unlist(lapply(w$x$data, function(x) x$text))
  expect_true(any(grepl("Shared responses: 1", hover, fixed = TRUE)))
  w <- plot(g, unit = "response", interactive = TRUE)
  ids <- Filter(function(z) identical(z$mode, "text"), w$x$data)
  expect_setequal(unlist(lapply(ids, function(z) z$textposition)), c("middle left", "middle right"))
  legend <- Filter(function(z) isTRUE(z$showlegend), w$x$data)
  expect_setequal(unlist(lapply(legend, function(z) z$name)), c("Student / Script", "Judge"))
  expect_match(w$x$layout$title$text, "Groups 2")
  # Only the response graph has two components with distinct colours.
  units <- if (mfrmr_full_regression()) c("person", "response") else "response"
  for (unit in units) {
    w <- plot(g, "components", unit = unit, interactive = TRUE)
    markers <- Filter(function(z) identical(z$mode, "markers"), w$x$data)
    fills <- unlist(lapply(markers, function(z) z$marker$color))
    expect_false(anyNA(fills))
    expect_equal(length(unique(fills)), nrow(summary(g, unit)$components))
  }
})
