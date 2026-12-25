test_that("IDs cannot merge during ingestion, matching or scoring", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  fit <- function(x, ...) fit_mfrm(x, "Person", fs, "Score", ...)
  id <- 1e15 + match(d$Person, unique(d$Person))
  x <- d
  x$Person <- id
  expect_error(fit(x), "ID.*Person.*row.*character")
  expect_error(fit(transform(x, Person = I(id))), "ID.*Person")
  expect_error(describe_mfrm_data(x, "Person", fs, "Score"), "ID.*Person")
  expect_error(mfrm_batch_fit(x, "Person", fs, "Score", score_matrix = cbind(d$Score)),
               "ID.*Person")
  expect_error(fit_mfrm_testlet(x, testlet = "Rater", facets = fs), "ID.*Person")
  x$Person <- sprintf("%.0f", id)
  x$Rater <- factor(c("01", "1", "2", "3")[match(d$Rater, unique(d$Rater))],
                    levels = c("01", "1", "2", "3"))
  f <- fit(x)
  expect_equal(f$n_person, 48)
  expect_identical(f$encoding$facet_levels[[1]], levels(x$Rater))
  expect_equal(f$loglik, fit(d)$loglik, tolerance = 1e-8)
  expect_equal(predict(update(f)), predict(f))
  row <- x[1, ]
  row$Person <- id[1]
  expect_error(predict(f, row), "ID.*Person")
  expect_error(predict(f, row, type = "wle"), "ID.*Person")
  row$Person <- x$Person[1]
  row$Rater <- id[1]
  expect_error(classification_table(f, rating_plan = row[fs]), "ID.*Rater")
  expect_error(fit(x, anchors = data.frame(Facet = "Rater", Level = id[1], Anchor = 0)), "ID.*Level")
  old <- f
  old$encoding$id_labels_checked <- NULL
  old$encoding$retained_data$Person <- id
  expect_error(update(old), "ID.*saved ratings")
})

test_that("assignment and rubric keys are checked before column selection", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  audit <- function(plan) describe_mfrm_data(d, "Person", fs, "Score", expected_design = plan)
  plan <- d[c("Person", fs)]
  other <- plan
  other$Person[1] <- "different"
  both <- cbind(plan, other["Person"])
  for (i in list(1:4, 4:1))
    expect_error(audit(setNames(both[i], names(both)[i])), "expected_design.*Person")
  plan$Person <- 1e15 + match(plan$Person, unique(plan$Person))
  expect_error(audit(plan), "ID.*expected_design.*Person")
  cs <- data.frame(Level = "Content", Min = 1, Max = 3, Max = 4, check.names = FALSE)
  for (i in list(1:4, 4:1))
    expect_error(fit_mfrm(d, "Person", fs, "Score", model = "PCM", step_facet = "Criterion",
                          category_support = setNames(cs[i], names(cs)[i])),
                 "category_support.*Max")
})

test_that("shared step models never acquire separate thresholds from support", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  cs <- data.frame(Level = unique(d$Criterion), Min = 1, Max = 4)
  for (support in list(NULL, cs)) {
    expect_error(fit_mfrm(d, "Person", fs, "Score", model = "RSM", step_facet = "Criterion",
                          category_support = support), "RSM.*step_facet.*PCM")
    expect_error(mfrm_batch_fit(list(d), "Person", fs, "Score", step_facet = "Criterion",
                                category_support = support, on_error = "record"), "RSM.*PCM")
  }
  expect_error(check_mfrm_connectivity(d, "Person", fs, "Score", step_facet = "Criterion"),
               "RSM.*PCM")
  common <- fit_mfrm(d, "Person", fs, "Score", step_facet = "Common",
                     category_support = data.frame(Level = "shared", Min = 1, Max = 4))
  expect_equal(nrow(common$steps), 3)
  expect_equal(predict(common), predict(fit_mfrm(d, "Person", fs, "Score")))
  separate <- fit_mfrm(d, "Person", fs, "Score", model = "PCM", step_facet = "Criterion",
                       category_support = cs)
  expect_equal(nrow(separate$steps), 12)
  expect_identical(separate$encoding$step_facet, "Criterion")
  separate$model <- "RSM"
  expect_error(update(separate), "saved RSM.*PCM")
})

test_that("fixed and group anchors use logit values, including numeric factor labels", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  fit <- function(...) fit_mfrm(d, "Person", fs, "Score", ...)
  a <- data.frame(Facet = "Rater", Level = "R01", Anchor = 0)
  for (value in list(as.difftime(1, units = "hours"), as.Date("2026-01-01"),
                     1+0i, structure(1, class = "encoded"))) {
    a$Anchor <- value
    expect_error(fit(anchors = a), "anchors.*logits")
    expect_error(fit_mfrm_testlet(d, testlet = "Rater", facets = fs, anchors = a), "anchors.*logits")
    g <- data.frame(Facet = "Rater", Level = "R01", Group = "pair")
    g$GroupValue <- value
    expect_error(fit(group_anchors = g), "group_anchors.*logits")
  }
  a$Anchor <- factor("-0.25")
  expect_equal(predict(fit(anchors = a)), predict(fit(anchors = transform(a, Anchor = -0.25))))
})

test_that("only eligible score columns define shared inferred rubric endpoints", {
  d <- load_mfrmr_data("example_core")
  d <- d[d$Person %in% utils::head(unique(d$Person), 12L), , drop = FALSE]
  fs <- c("Rater", "Criterion")
  cs <- data.frame(Level = "Content", Min = 1, Max = 4)
  batch <- function(y, ...) suppressWarnings(mfrm_batch_fit(d, "Person", fs, "Score",
    score_matrix = y, model = "PCM", step_facet = "Criterion", category_support = cs,
    mml_integration = "fixed", quad_points = 15L, on_error = "record", ...))
  ref <- batch(cbind(good = d$Score))$good
  k <- which(d$Criterion == "Content")[2]
  y <- cbind(high = d$Score, good = d$Score, low = d$Score)
  y[k, c(1, 3)] <- c(5, 0)
  y[1, 1] <- NA
  for (mat in list(y, y[, c(2, 3, 1)])) {
    b <- batch(mat)
    expect_match(b$high$error, paste0("input row ", k, ".*category_support.*Content"))
    expect_match(b$low$error, "category_support")
    expect_equal(b$good$rating_min, 1)
    expect_equal(b$good$rating_max, 4)
    expect_identical(b$good$readiness$ready, ref$readiness$ready)
    expect_equal(b$good$n_free_par, ref$n_free_par)
    expect_equal(predict(b$good), predict(ref))
  }
  expect_error(mfrm_batch_fit(d, "Person", fs, "Score", score_matrix = y[, 2:3], model = "PCM",
                              step_facet = "Criterion", category_support = cs), "category_support")
  other <- which(d$Criterion != "Content")[1L]
  y[other, 1] <- 6
  y[other, 3] <- 5
  y[k, 3] <- 99
  b <- batch(y, missing_codes = 99)
  expect_equal(b$good$rating_max, 5)
  expect_equal(b$low$rating_max, 5)
  expect_match(b$high$error, "category_support")
  expect_equal(batch(y, missing_codes = 99, rating_max = 6)$good$rating_max, 6)
})

test_that("encoding failure in a background table cannot change another column's rubric", {
  d <- load_mfrmr_data("example_core")
  pd <- unique(d[c("Person", "Group")])
  y <- cbind(good = d$Score, bad = d$Score)
  y[1, 2] <- 5
  batch <- function(x, p) mfrm_batch_fit(d, "Person", c("Rater", "Criterion"),
    "Score", score_matrix = x, person_data = p, population_formula = ~Group,
    on_error = "record", rating_min = 1)
  y[1, 1] <- NA
  notices <- character()
  b <- withCallingHandlers(batch(y, list(good = pd, bad = pd[-1, ])), warning = function(w) {
    notices <<- c(notices, conditionMessage(w))
    invokeRestart("muffleWarning")
  })
  expect_equal(sum(grepl("Omitted 1 rating row", notices)), 1)
  expect_match(b$bad$error, "person_data")
  expect_equal(b$good$rating_max, 4)
  ref <- suppressWarnings(batch(y[, 1, drop = FALSE], list(good = pd)))
  expect_equal(predict(b$good), predict(ref$good))
})
