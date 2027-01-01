test_that("the viewer checks launch arguments before requiring Shiny", {
  for (port in list("3000", 0, 1.5, 65536, Inf, NA_real_, 1:2)) {
    expect_error(mfrmr_viewer(port, run = FALSE), "port")
  }
  expect_error(mfrmr_viewer(run = NA), "TRUE or FALSE")
  expect_error(mfrmr_viewer(run = FALSE, launch.browser = c(TRUE, FALSE)), "TRUE or FALSE")
  if (!requireNamespace("shiny", quietly = TRUE) || utils::packageVersion("shiny") < "1.7.0") {
    expect_error(mfrmr_viewer(run = FALSE), "shiny")
  } else {
    app <- mfrmr_viewer(port = 65535L, launch.browser = FALSE, run = FALSE)
    expect_s3_class(app, "shiny.appobj")
    expect_identical(app$options$host, "127.0.0.1")
    expect_equal(app$options$port, 65535)
    expect_false(app$options$launch.browser)
  }
})

# The installed import and analysis code also runs without Shiny.
viewer <- new.env(parent = baseenv())
sys.source(system.file("viewer", "analysis.R", package = "mfrmr", mustWork = TRUE), viewer)

test_that("CSV import preserves literal IDs and rejects ambiguous fields", {
  path <- tempfile(fileext = ".csv")
  read_csv <- function(lines) {
    writeLines(lines, path, useBytes = TRUE)
    viewer$read_ratings(path)
  }
  header <- "Unit ID,Rater,Score"
  x <- read_csv(c(paste0("\ufeff", header), '001,"A,B",1', '01,"A""B",NA'))
  expect_identical(x[["Unit ID"]], c("001", "01"))
  expect_identical(x$Rater, c("A,B", 'A"B'))
  expect_identical(x$Score, c("1", "NA"))
  for (bad in c('001,A"B",1', "001,A", "001,A,1,2")) {
    expect_error(read_csv(c(header, bad)), "fields")
  }
  expect_error(read_csv(c("Unit,Unit,Score", "001,A,1")), "duplicate")
  writeBin(as.raw(c(65, 0, 66)), path)
  expect_error(viewer$read_ratings(path), "UTF-8")
})

test_that("missing scores change the retained roster but not the declared scale", {
  x <- data.frame(id = sprintf("%03d", 1:6), judge = "A",
                  grade = c("0", "2.0", "", "NA", "99.0", "99"))
  p <- viewer$plan(x, FALSE, "id", "grade", "judge", 0, 3, "99", "RSM", "CML", NULL, NULL)
  expect_identical(p$ratings$id, c("001", "002"))
  expect_identical(p$ratings$grade, c(0L, 2L))
  expect_equal(c(p$rows, p$persons, p$retained), c(6, 6, 2))
  expect_equal(p$unused, c(1, 3))
  prepare <- function(data, missing = "99") {
    viewer$prepare_ratings(data, "id", "grade", "judge", 0, 3, missing)
  }
  expect_error(prepare(x, "0"), "overlaps")
  expect_error(prepare(x[3:6, ]), "No ratings")
  expect_error(prepare(transform(x, id = " 01")), "IDs")
  for (bad in c("1.5", "4", "NaN", "2e0")) {
    expect_error(prepare(transform(x, grade = replace(grade, 2, bad))), "row 2")
  }
})

test_that("model choices use only the relevant threshold and discrimination facets", {
  plan <- function(model, method, step = "Criterion", slope = "Rater") {
    viewer$plan(mfrmr_example_core, TRUE, "Person", "Score", c("Rater", "Criterion"),
                1, 4, "", model, method, step, slope)$params
  }
  rsm <- plan("RSM", "JML")
  expect_null(rsm$step_facet)
  expect_null(rsm$slope_facet)
  pcm <- plan("PCM", "CML")
  expect_identical(pcm$step_facet, "Criterion")
  expect_null(pcm$slope_facet)
  gm <- plan("GPCM", "MML")
  expect_identical(gm$step_facet, "Criterion")
  expect_identical(gm$slope_facet, "Rater")
  expect_error(plan("PCM", "JML", step = "Person"), "threshold")
  expect_error(plan("GPCM", "MML", slope = NULL), "discrimination")
  for (method in c("JML", "CML")) expect_error(plan("GPCM", method), "MML")
})

test_that("viewer downloads reproduce the current CSV fit and expire on a settings change", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  path <- tempfile(fileext = ".csv")
  x <- mfrmr_example_core
  x$Rater[x$Rater == "R01"] <- "<A&B>"
  utils::write.csv(rbind(x, transform(x[1, ], Score = 99L)), path, row.names = FALSE)
  app <- mfrmr_viewer(run = FALSE)
  viewer_env <- environment(app$serverFuncSource())
  inspect <- viewer_env$inspect_design
  inspections <- 0L
  viewer_env$inspect_design <- function(p) {
    inspections <<- inspections + 1L
    inspect(p)
  }
  defer <- viewer_env$deferred_view
  images <- 0L
  viewer_env$deferred_view <- function(view) defer({
    images <<- images + 1L
    view
  })
  draw <- viewer_env$figure_result
  figures <- character()
  viewer_env$figure_result <- function(value, alt, ...) {
    figures <<- c(figures, alt)
    draw(value, alt, ...)
  }
  shiny::testServer(app$serverFuncSource(), {
    session$setInputs(source = "csv", file = data.frame(datapath = path),
                      person = "Person", score = "Score", facets = c("Rater", "Criterion"),
                      lo = 1, hi = 4, missing = "99", model = "RSM", method = "JML")
    expect_null(result())
    session$setInputs(network = "1")
    session$setInputs(run = 1L)
    expect_identical(figures, "Assignment network")
    session$setInputs(section = "Wright map")
    expect_match(output$wright$html, "data:image/png", fixed = TRUE)
    expect_identical(figures, c("Assignment network", "Wright map"))
    expect_true(current()$info$converged)
    expect_identical(current()$info$method, "JML")
    expect_equal(current()$info$n_obs, nrow(x))
    session$setInputs(section = "Analysis history")
    expect_match(output$history_view$html, "Import CSV", fixed = TRUE)
    expect_match(output$code, "category_curves", fixed = TRUE)
    expect_identical(images, 1L)
    html <- paste(readLines(output$report, encoding = "UTF-8"), collapse = "\n")
    expect_identical(images, 4L)
    expect_match(html, "&lt;A&amp;B&gt;", fixed = TRUE)
    expect_false(grepl("<A&B>", html, fixed = TRUE))
    replayed <- new.env(parent = baseenv())
    replayed$file.choose <- function() path
    invisible(utils::capture.output(source(output$script, local = replayed)))
    expect_equal(mfrmr::tidy(replayed$fit), current()$facets)
    expect_equal(mfrmr::tidy(replayed$fit, component = "steps"), current()$steps)
    session$setInputs(method = "MML")
    expect_null(result())
    expect_error(current(), class = "shiny.silent.error")
    expect_identical(inspections, 1L)
    expect_equal(sort(figures), sort(c("Assignment network", "Wright map",
      "Category characteristic curves", "Fit pathway", "Residual Q-Q plot")))
    session$setInputs(network = "2")
    expect_equal(sum(figures == "Assignment network"), 2L)
  })
})

test_that("the viewer separates shared work and saves only the current contrast", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  path <- tempfile(fileext = ".csv")
  x <- mfrmr_example_core
  x$Take <- ifelse(x$Rater %in% c("R01", "R02"), "a", "b")
  utils::write.csv(x, path, row.names = FALSE)
  shiny::testServer(make_viewer_server(), {
    session$setInputs(source = "csv", file = data.frame(datapath = path),
                      person = "Person", score = "Score", facets = c("Rater", "Criterion"),
                      lo = 1, hi = 4, model = "RSM", method = "MML", judge = "Rater", work = "Take")
    session$setInputs(run = 1)
    w <- current()$overlap
    expect_equal(c(w$persons, w$groups, w$direct, w$possible), c(1, 2, 2, 6))
    expect_equal(w$pairs$Shared, c(48, 48))
    expect_equal(w$counts$Ratings, rep(192, 4))
    expect_equal(w$counts$Units, rep(48, 4))
    expect_null(current()$comparison)
    session$setInputs(compare_facet = "Rater", first = "R01", second = "R02")
    z <- current()$comparison$table
    expect_equal(z$SharedResponses, 48)
    expect_equal(z$Status, "provided")
    expect_match(output$difference$html, "R01 minus R02")
    expect_true(any(grepl("R01 minus R02", readLines(output$report, encoding = "UTF-8"))))
    env <- new.env(parent = baseenv())
    env$file.choose <- function() path
    invisible(utils::capture.output(source(output$script, local = env)))
    expect_equal(summary(env$comparison), z)
    session$setInputs(second = "R01")
    expect_match(output$difference$html, "different levels")
    expect_null(current()$comparison)
    expect_false(grepl("mfrm_contrasts", current()$code))
    session$setInputs(work = "Person")
    expect_null(result())
    expect_equal(design()$overlap$groups, 1)
  })
})

test_that("design, plots and a selected bias analysis travel together", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  shiny::testServer(make_viewer_server(), {
    session$setInputs(source = "sample", person = "Person", score = "Score",
                      facets = c("Rater", "Criterion"), lo = 1, hi = 4,
                      model = "RSM", method = "MML")
    expect_match(output$content$html, "Which effects can be separated?")
    expect_match(output$content$html, "Note.")
    session$setInputs(run = 1L)
    expect_null(current()$bias)
    session$setInputs(target = "Rater", context = "Criterion", curve_row = "2")
    session$setInputs(screen = 1L)
    b <- current()$bias
    expect_equal(nrow(b$table), 16)
    expect_equal(nrow(b$pairwise), 24)
    html <- paste(readLines(output$report, encoding = "UTF-8"), collapse = "\n")
    expect_length(gregexpr("data:image/png", html, fixed = TRUE)[[1]], 6)
    expect_match(html, '<meta charset="UTF-8"', fixed = TRUE)
    expect_match(html, "Content-Security-Policy", fixed = TRUE)
    expect_match(html, "<style", fixed = TRUE)
    expect_match(html, ".table-note", fixed = TRUE)
    expect_match(html, "no separate response ID")
    expect_match(html, "Verify how extra ratings were assigned")
    expect_match(html, "selected facet locations (-0.695 logits)", fixed = TRUE)
    expect_match(html, "Table 13")
    expect_match(html, "Table 14")
    expect_match(html, "positive difference indicates lower expected ratings")
    env <- new.env(parent = baseenv())
    invisible(utils::capture.output(sys.source(output$script, env)))
    expect_equal(env$bias$table$BiasSize, b$table[["Shift (logits)"]])
    expect_equal(env$bias$pairwise$pAdj, b$pairwise[["Holm p"]])
    expect_true(all(c("network", "wright_plot", "category_curves_plot",
                      "pathway_plot", "residual_qq_plot", "bias_plot") %in% names(env)))
    if (requireNamespace("openxlsx", quietly = TRUE)) {
      sheets <- openxlsx::getSheetNames(output$workbook)
      expect_true(all(vapply(c("13", "14"), function(i) any(grepl(i, sheets)), logical(1))))
    }
    session$setInputs(context = "Rater")
    expect_null(current()$bias)
    expect_false(can_export())
    expect_false(grepl("estimate_bias", current()$code))
    session$setInputs(screen = 2L)
    expect_match(output$bias_result$html, "different fitted facets")
    expect_false(can_export())
  })
})

test_that("facet choices show input variation and preserve literal column names", {
  d <- data.frame(batch = "B", row = 1:4, assessor = c("01","1","01","1"),
                  bad = c("a","", "b","b"), stage = c(1,1,2,2))
  names(d)[3] <- "Judge & panel"
  choices <- viewer$facet_candidates(d)
  expect_equal(unname(choices), c("Judge & panel", "stage", "batch", "row", "bad"))
  expect_equal(names(choices), c("Judge & panel (2 levels)", "stage (2 levels)",
                                 "batch (constant)", "row (all unique)", "bad (check IDs)"))
})

test_that("listed grades retain missingness and unused categories without inferring a scale", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  local({
    plan <- environment(make_viewer_server())$plan
    x <- data.frame(unit = c("01","1","1","2","2"), marker = "a",
                    grade = c("0.30","0.30000000000000004","1.5","99.0",""))
    prep <- function(grades = "0.3, 1, 1.5", missing = "99") {
      plan(x, FALSE, "unit", "grade", "marker", NULL, NULL, missing,
           "RSM", "MML", NULL, NULL, grade_list = grades)
    }
    p <- prep()
    expect_equal(p$ratings$grade, c(.3, .3, 1.5))
    expect_equal(p$unused, 1)
    expect_equal(c(p$rows, p$persons, p$retained), c(5,3,2))
    expect_equal(p$params$rating_levels, c(.3, 1, 1.5))
    expect_null(p$params$rating_min)
    expect_null(p$params$rating_max)
    expect_error(prep(missing = "0.30000000000000004"), "overlaps")
    expect_error(prep("0, 0.5, 1, 1.5"), "data row 1")
    for (bad in c("", "0", "0,1,", "1,,2", "1,0", "0,1,1", "1,NaN", "Inf,2", "1:4",
                  paste(0:100, collapse = ","))) expect_error(prep(bad))
  })
})

test_that("a decimal CSV, its displays and the replay use the same ordered rubric", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  d <- mfrmr_example_core
  d$Score <- (d$Score + 1) / 2
  path <- tempfile(fileext = ".csv")
  utils::write.csv(d, path, row.names = FALSE)
  shiny::testServer(make_viewer_server(), {
    session$setInputs(source="csv", file=data.frame(datapath=path), person="Person",
                      score="Score", facets=c("Rater","Criterion"), model="RSM", method="MML",
                      scale="integers", lo=1, hi=4)
    expect_match(output$observed$html, "Decimal scores found")
    expect_match(conditionMessage(settings()), "List all scores")
    session$setInputs(scale="list", grades="1, 1.5, 2, 2.5")
    expect_match(output$content$html, "Descriptive statistics")
    expect_match(output$content$html, "Help for Descriptive statistics")
    expect_match(output$content$html, "Score 1.5")
    session$setInputs(run=1L)
    expect_true(current()$info$converged)
    expect_equal(current()$fit$rating_levels, c(1,1.5,2,2.5))
    expect_match(output$content$html, "Descriptives")
    session$setInputs(target="Rater", context="Criterion")
    session$setInputs(screen=1L)
    html <- paste(readLines(output$report, encoding="UTF-8"), collapse=" ")
    expect_match(html, "The first step is from 1 to 1.5")
    expect_match(html, "Observed index total")
    expect_match(html, 'aria-label="Help for Descriptive statistics"', fixed=TRUE)
    env <- new.env(parent=baseenv())
    env$file.choose <- function() path
    invisible(utils::capture.output(sys.source(output$script, env)))
    expect_equal(env$descriptives$overall$Mean, mean(d$Score))
    expect_equal(env$descriptives$overall$SD, stats::sd(d$Score))
    expect_equal(env$descriptives$frequencies$Ratings, as.integer(table(d$Score)))
    expect_equal(mfrmr::tidy(env$fit), current()$facets)
    session$setInputs(grades="1, 2, 2.5")
    expect_null(result())
    expect_null(bias())
    expect_match(conditionMessage(settings()), "outside the declared grades")
  })
})

test_that("practice data, guidance and downloads follow the selected example", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  shiny::testServer(make_viewer_server(), {
    session$setInputs(source = "sample", person = "Person", score = "Score",
                      facets = c("Rater", "Criterion"), model = "RSM", method = "MML",
                      lo = 1, hi = 4)
    expect_identical(data(), mfrmr_example_core)
    expect_match(output$guide$html, "R01 or R04")
    session$setInputs(example = "operational")
    expect_identical(data(), mfrmr_example_operational)
    expect_equal(nrow(settings()$ratings), 282L)
    expect_match(output$guide$html, "Two of six raters")
    session$setInputs(example = "half", grades = "1, 1.5, 2, 2.5")
    half <- mfrmr_example_core
    half$Score <- (half$Score + 1) / 2
    expect_equal(data(), half)
    path <- output$example_csv
    expect_equal(utils::read.csv(path)$Score, half$Score)
    expect_equal(settings()$params$rating_levels, c(1, 1.5, 2, 2.5))
    session$setInputs(fit_example = 1)
    expect_match(output$guide$html, "Category curves")
    expect_match(output$guide$html, "Check your interpretation")
    expect_match(paste(readLines(output$report, encoding = "UTF-8"), collapse = " "),
                 "Simulated example / Half-point grades")
    env <- new.env(parent = baseenv())
    invisible(utils::capture.output(sys.source(output$script, env)))
    expect_equal(env$raw, half)
    expect_equal(mfrmr::tidy(env$fit), current()$facets)
    session$setInputs(reset_example = 1L)
    expect_null(result())
    expect_false(grepl("Check your interpretation", output$guide$html))
    session$setInputs(example = "bias")
    expect_null(result())
    expect_identical(data(), mfrmr_example_bias)
    expect_match(output$guide$html, "Accuracy")
    expect_null(settings()$params$rating_levels)
    session$setInputs(fit_example = 2, target = "Rater", context = "Criterion")
    expect_false(grepl("Check your interpretation", output$guide$html))
    session$setInputs(screen = 1)
    expect_match(output$guide$html, "Holm p = 0.114", fixed = TRUE)
    expect_match(output$guide$html, "compare Accuracy with Organization")
    expect_match(output$bias_result$html, "positive difference indicates lower expected ratings")
    session$setInputs(context = "Rater")
    expect_false(grepl("Check your interpretation", output$guide$html))
    session$setInputs(method = "JML")
    expect_match(output$guide$html, "Reset example")
    session$setInputs(source = "csv", file = data.frame(datapath = path),
                      scale = "list", grades = "1, 1.5, 2, 2.5")
    expect_null(example_id())
    expect_null(settings()$example)
    expect_false(settings()$sample)
    expect_equal(settings()$ratings$Score, half$Score)
  })
})
