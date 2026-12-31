bias_viewer <- new.env(parent = baseenv())
sys.source(system.file("viewer", "bias.R", package = "mfrmr", mustWork = TRUE), bias_viewer)

test_that("viewer bias keeps the chosen direction, separate test families and replayable names", {
  ratings <- load_mfrmr_data("example_bias")
  facets <- c('Judge "ID"', "Scale & task")
  names(ratings)[match(c("Rater", "Criterion"), names(ratings))] <- facets
  fit <- fit_mfrm(ratings, "Person", facets, "Score", method = "JML")
  run <- bias_viewer$viewer_bias
  expect_error(run(fit, facets[1], facets[1]), "different fitted facets")
  expect_error(run(fit, "Person", facets[1]), "different fitted facets")
  expect_error(run(fit, NULL, "all"), "different fitted facets")
  b <- run(fit, facets[1], facets[2])
  cells <- b$table
  pairs <- b$pairwise
  expect_equal(c(nrow(cells), nrow(pairs)), c(16L, 24L))
  n <- cells[["Active rows"]]
  expect_equal(n, rep(24L, 16))
  planted <- cells$Target == "R04" & cells$Context == "Accuracy"
  expect_lt(cells[["Mean observed minus expected"]][planted], 0)
  expect_gt(cells[["Shift (logits)"]][planted], 0)
  expect_match(b$note, "lower expected ratings")
  expect_match(b$note, "unadjusted")
  expect_match(b$note, "RajuSA-Welch")
  expect_length(b$warnings, 0L)
  for (x in list(cells, pairs)) {
    expect_true(any(x[["Holm p"]] < 1))
    expect_equal(x[["Holm p"]], stats::p.adjust(x$p, "holm"))
    expect_equal(x[["95% upper"]] - x[["95% lower"]], 2 * stats::qt(.975, x$df) * x$SE)
  }
  index <- function(id, ctx) match(paste(id, ctx), paste(cells$Target, cells$Context))
  i <- index(pairs$Target, pairs[["Context 1"]])
  j <- index(pairs$Target, pairs[["Context 2"]])
  shift <- cells[["Shift (logits)"]]
  expect_equal(pairs[["Difference (logits)"]], shift[i] - shift[j])
  v <- cells$SE^2
  df <- (v[i] + v[j])^2 / (v[i]^2 / (n[i] + 1) + v[j]^2 / (n[j] + 1)) *
    (n[i] + n[j] - 2) / (n[i] + n[j] + 2)
  expect_equal(pairs$df, floor(round(df, 10)))
  expect_equal(sort(b$plot$data$Est), sort(shift))
  expect_null(b$plot$labels$title)
  expect_null(b$plot$labels$subtitle)

  replay <- new.env(parent = baseenv())
  replay$fit <- unserialize(serialize(fit, NULL))
  invisible(utils::capture.output(eval(parse(text = b$code), replay)))
  expect_equal(replay$bias$table$BiasSize, shift)
  expect_equal(replay$bias$pairwise$pAdj, pairs[["Holm p"]])
  expect_identical(replay$bias$endpoint_adjustment, "facets")
  expect_equal(replay$bias_plot$data, b$plot$data)
})

test_that("an endpoint singleton keeps its shift but has no test or interval", {
  d <- mfrmr_example_core
  target <- d$Rater == "R01" & d$Criterion == "Accuracy"
  d$Score[target] <- 1L
  d <- d[-which(target)[-1L], ]
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "CML",
                  model = "PCM", step_facet = "Criterion", rating_min = 1, rating_max = 4)
  b <- bias_viewer$viewer_bias(fit, "Rater", "Criterion")
  cell <- b$table[b$table[["Active rows"]] == 1L, ]
  expect_equal(cell[["Observed total"]], 1)
  expect_equal(cell[["Adjusted total"]], 1.5)
  expect_true(is.finite(cell[["Shift (logits)"]]))
  expect_match(b$warnings, "withheld")
  for (x in list(b$table, b$pairwise)) {
    held <- x$Inference == "review_required"
    expect_true(any(held) && any(!held))
    expect_true(all(x$Reason[held] == "insufficient_degrees_of_freedom"))
    expect_true(all(is.na(x[held, c("95% lower", "95% upper", "t", "p", "Holm p")])))
    expect_equal(x[["Holm p"]], stats::p.adjust(x$p, "holm"))
  }
})

test_that("declared halo dependence holds both GMFRM tests and plotted intervals", {
  fit <- fit_mfrm(mfrmr_example_core, "Person", c("Rater", "Criterion"), "Score",
                  model = "GPCM", method = "MML", slope_facet = "Rater", step_facet = "Criterion",
                  rating_records = list(dependence = "halo"))
  b <- bias_viewer$viewer_bias(fit, "Criterion", "Rater")
  expect_true(all(b$table$Target %in% mfrmr_example_core$Criterion))
  expect_true(all(is.finite(b$table[["Shift (logits)"]])))
  expect_match(b$warnings, "All tests are withheld")
  for (x in list(b$table, b$pairwise)) {
    expect_true(all(x$Reason == "local_dependence"))
    expect_true(all(is.na(x[c("SE", "95% lower", "95% upper", "p", "Holm p")])))
  }
  expect_true(all(is.na(b$plot$data$Low) & is.na(b$plot$data$High)))
})

test_that("the viewer checks the dense grid and observed context pairs before fitting local shifts", {
  facets <- c("Rater", "Task")
  size <- function(grid, rows) bias_viewer$check_bias_size(
    list(facets = facets, facet_n_levels = grid, facet_mat0 = rows), facets)
  expect_silent(size(c(2, 1000), cbind(0L, rep(1L, 1000))))
  expect_error(size(c(2, 1000), cbind(0L, 0:999)), "499500 contrasts")
  expect_error(size(c(50000, 50000), cbind(0L, 0L)), "256 MiB")
})
