test_that("role review treats other rubric columns as candidates, never as inferred roles", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  v <- environment(mfrmr_viewer(run = FALSE)$serverFuncSource())
  x <- data.frame(ID = c("01", "02", "03", "04"), Rater = c("01", "02"),
                  Accuracy = c("1", "1.5", "2", "2"), Fluency = c("1.5", "99.0", "", "2"),
                  Group = c("control", "test"), Total = c("3", "2", "4", "2"),
                  Absent = c("", "NA"), check.names = FALSE)
  names(x)[4] <- "Fluency, <test>"
  p <- v$plan(x, FALSE, "ID", "Accuracy", "Rater", NULL, NULL, "99",
              "RSM", "MML", NULL, NULL, grade_list = "1,1.5,2")
  expect_identical(v$other_score_columns(x, p), c("Rater", "Fluency, <test>"))
  expect_identical(names(p$ratings), c("ID", "Accuracy", "Rater"))
  expect_identical(p$ratings$ID, x$ID)
  fields <- v$variable_overview(x)
  expect_equal(fields[[4]]$missing, 1)
  expect_equal(fields[[4]]$count, 3)
  html <- as.character(v$variable_table(fields, "ID", "Accuracy", "Rater", NULL))
  expect_match(html, "Fluency, &lt;test&gt;", fixed = TRUE)
  expect_false(grepl("<test>", html, fixed = TRUE))
  expect_length(v$other_score_columns(x[c("ID", "Accuracy", "Total", "Absent")], p), 0)
})

test_that("a single fit requires review of possible extra ratings and expires on change", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  path <- tempfile(fileext = ".csv")
  on.exit(unlink(path))
  d <- mfrmr_example_core
  d$Another <- 5 - d$Score
  utils::write.csv(d, path, row.names = FALSE)
  shiny::testServer(mfrmr_viewer(run = FALSE)$serverFuncSource(), {
    session$setInputs(source = "csv", file = data.frame(datapath = path),
                       person = "Person", score = "Score", facets = c("Rater", "Criterion"),
                       lo = 1, hi = 4, missing = "", model = "RSM", method = "MML")
    expect_identical(alternatives(), "Another")
    expect_match(output$editor$html, "Variables")
    expect_match(output$variable_table$html, "Role for Another")
    expect_match(output$content$html, "Check for multiple score columns")
    session$setInputs(run = 1L)
    expect_null(result())
    session$setInputs(confirm_score = 1L)
    expect_true(confirmed())
    session$setInputs(run = 2L)
    expect_true(result()$info$converged)
    expect_true("Confirm one score per row" %in% history()$Action)
    expect_false("Another" %in% names(settings()$ratings))
    expect_match(output$content$html, "sensitivity analysis")
    session$setInputs(score = "Another")
    expect_null(result())
    expect_false(confirmed())
    expect_identical(alternatives(), "Score")
    session$setInputs(facets = c("Rater", "Criterion", "Score"))
    expect_identical(alternatives(), "Score")
    session$setInputs(confirm_score = 2L, run = 3L)
    session$setInputs(hi = 5)
    expect_false(confirmed())
    expect_null(result())
    session$setInputs(file = data.frame(datapath = path, size = file.size(path)))
    expect_false(confirmed())
  })
})

test_that("an early layout hint identifies possible separate scores without assigning roles", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  v <- environment(mfrmr_viewer(run = FALSE)$serverFuncSource())
  x <- data.frame(Unit = letters[1:6], Rater = c("01", "02"),
                  Accuracy = c(1, 1.5, 2), Content = c(2, 1, 1.5),
                  Other = c("NA", ""), Task = "A")
  info <- list(person = "", score = "", facets = NULL)
  fields <- v$variable_overview(x)
  guide <- function(cols, p) as.character(v$setup_guide(cols, info, p, NULL, NULL, FALSE, NULL))
  expect_match(guide(NULL, NULL), "Start with one rating")
  expect_match(guide(fields, list()), "Accuracy, Content")
  expect_match(guide(fields, list()), "Still needed")
  expect_false(grepl("separate score columns", guide(fields[-4L], list())))
  info <- list(person = "Unit", score = "Accuracy", facets = "Rater")
  expect_match(guide(fields, simpleError("Enter the minimum score")), "Check the rating scale")
  expect_match(guide(fields, simpleError("Missing column")), "Review the inputs")
})

test_that("First Read distinguishes unavailable, zero and positive shared responses", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  path <- tempfile(fileext = ".csv")
  on.exit(unlink(path))
  x <- mfrmr_example_core
  x$Take <- ifelse(x$Rater %in% c("R01", "R02"), "a", "b")
  utils::write.csv(x, path, row.names = FALSE)
  shiny::testServer(mfrmr_viewer(run = FALSE)$serverFuncSource(), {
    session$setInputs(source = "csv", file = data.frame(datapath = path),
      person = "Person", score = "Score", facets = c("Rater", "Criterion"),
      lo = 1, hi = 4, model = "RSM", method = "MML")
    expect_match(output$route$html, "Assignment network")
    session$setInputs(run = 1L)
    session$setInputs(compare_facet = "Rater", first = "R04", second = "R01")
    expect_match(output$sharing$html, "Shared responses were not assessed")
    session$setInputs(judge = "Rater", work = "Take")
    expect_null(result())
    session$setInputs(run = 2L)
    session$setInputs(compare_facet = "Rater", first = "R04", second = "R01")
    expect_equal(comparison()$table$SharedPersons, 48)
    expect_equal(comparison()$table$SharedResponses, 0)
    expect_match(output$sharing$html, "No identical response")
    expect_match(output$sharing$html, "Response ID is Take")
    expect_match(output$sharing$html, "Shared responses")
    expect_match(output$sharing$html, "R04 minus R01[.]")
    session$setInputs(first = "R02")
    expect_equal(comparison()$table$SharedResponses, 48)
    expect_match(output$sharing$html, "Identical responses at both levels: 48")
  })
})

test_that("large rater networks open on overlap by connected group and replay the plot", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  v <- environment(mfrmr_viewer(run = FALSE)$serverFuncSource())
  x <- expand.grid(Person = paste0("P", 1:4), Rater = paste0("R", 1:26))
  x$Take <- ifelse(as.integer(x$Rater) <= 13, "a", "b")
  x$Score <- rep(1:4, 26)
  links <- check_mfrm_connectivity(x, "Person", "Rater", "Score", rating_min = 1,
    rating_max = 4, keep_graph = TRUE, rater_facet = "Rater", response_id = "Take")
  choices <- v$network_choices(list(links = links))
  expect_identical(choices[[1]]$args, list(type = "overlap", unit = "response"))
  expect_identical(choices[[3]]$args$type, "raters")
  for (i in 1:2) {
    result <- v$network_plot(links, choices[[i]])
    expect_match(result$plot$labels$caption, paste("Connected groups:", 3 - i))
    expect_equal(sum(result$plot$data$Count == 4, na.rm = TRUE), 26 * c(12, 25)[i])
    replay <- new.env()
    replay$links <- links
    eval(parse(text = result$code), envir = replay)
    expect_identical(replay$network$data, result$plot$data)
  }
})

test_that("the selected rater survives the audit, plan, fitted diagnostics and replay", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  v <- environment(mfrmr_viewer(run = FALSE)$serverFuncSource())
  d <- mfrmr_example_core
  x <- data.frame(Person = d$Person, Score = d$Score, Teacher = d$Rater,
                  Examiner = paste0("E", match(d$Criterion, unique(d$Criterion))))
  x$Recording <- paste(x$Examiner, x$Person)
  packed <- v$pack_input(x)
  x <- v$restore_input(packed$text, packed$sha)
  ids <- c("Person", "Teacher", "Examiner")
  for (work in c("Recording", "Person")) {
    roster <- x[union(ids, work)]
    p <- v$plan(x, FALSE, "Person", "Score", ids[-1L], 1, 4, "", "RSM", "MML",
                NULL, NULL, judge = "Teacher", work = work)
    p <- v$attach_audit(p, x, packed, roster, v$pack_input(roster))
    r <- v$estimate(p)
    expect_identical(p$use_plan, work == "Person")
    expect_identical(r$design$links$graph$rater, "Teacher")
    expect_setequal(r$category_use$Rater, x$Teacher)
    expect_equal(r$category_use$Ratings, rep(192, 4L))
    expect_match(as.character(v$results_view(r, p)), "Category use by rater")
    expect_match(v$quarto_source(r), r$code, fixed = TRUE)
    saved <- new.env(parent = baseenv())
    invisible(utils::capture.output(eval(parse(text = r$code), saved)))
    expect_identical(saved$links$graph$rater, "Teacher")
    fit <- unserialize(serialize(saved$fit, NULL))
    expect_identical(fit$encoding$rating_records$rater, "Teacher")
    expect_equal(fit$encoding$rating_records$plan, if (p$use_plan) roster[ids])
    expect_identical(summary(fit)$category_use, r$category_use)
    expect_equal(tidy(fit), r$facets)
  }
})

test_that("viewer guidance distinguishes location contrasts from crossing rating curves", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  v <- environment(mfrmr_viewer(run = FALSE)$serverFuncSource())
  x <- mfrmr_example_operational
  roster <- mfrmr_example_operational_design
  nd <- data.frame(Rater = rep(c("R04", "R05"), 2), Criterion = "Language")
  theta <- rep(c(-1.5, 1.5), each = 2)
  for (model in c("RSM", "GPCM")) {
    p <- v$plan(x, TRUE, "Person", "Score", c("Rater", "Criterion"), 1, 4, "",
                model, "MML", "Criterion", "Rater", example = "operational")
    p <- v$attach_audit(p, x, v$pack_input(x), roster, v$pack_input(roster))
    r <- v$estimate(p)
    expected <- predict(r$fit, nd, theta = theta)
    probs <- predict(r$fit, nd, theta = theta, type = "probs")
    expect_equal(expected, drop(probs %*% (1:4)))
    html <- as.character(v$results_view(r, p))
    if (model == "GPCM") {
      expect_gt(expected[1], expected[2])
      expect_lt(expected[3], expected[4])
      expect_match(html, "Discrimination can vary by Rater")
      expect_match(html, "locations alone cannot rank expected ratings")
      expect_false(grepl("higher means stricter|Higher rater locations indicate stricter", html))
      expect_null(v$practice_answer("core", r, NULL))
      expect_match(v$quarto_source(r), "paragraph(details$location_note)", fixed = TRUE)
    } else {
      expect_gt(expected[1], expected[2])
      expect_gt(expected[3], expected[4])
      expect_null(r$location_note)
      expect_match(html, "a higher location predicts a lower score")
    }
  }
})
