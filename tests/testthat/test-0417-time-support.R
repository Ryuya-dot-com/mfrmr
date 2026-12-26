test_that("change labels cannot merge distinct recordings", {
  d <- data.frame(teacher = "A", tape = c(1, 1 + .Machine$double.eps), visit = 1:2)
  expect_error(mfrm_change_design(d, "teacher", "tape", "visit", 1:2), "Unsafe numeric ID in tape")
})

test_that("a within-occasion comparison can survive with no stable references", {
  d <- expand.grid(tape = 1:6, teacher = c("A", "B"), visit = 1:2)
  d$group <- ifelse(d$teacher == "A", "trained", "control")
  d$score <- (d$tape + as.integer(d$teacher)) %% 3L
  s <- mfrm_change_design(d, "teacher", "tape", "visit", 1:2, "group",
                          c("trained", "control"), reference_by_occasion = TRUE)
  fit <- fit_mfrm(s$data, "ChangeReference", "ChangeTarget", "score", method = "JML",
                  rating_min = 0, rating_max = 2, warn_connectivity = FALSE)
  out <- mfrm_change_estimates(fit, s)
  diff_row <- out$Contrast == "difference"
  expect_identical(out$Status == "provided", diff_row)
  expect_identical(out$SharedReferences, rep(0L, 4))
  expect_identical(out$SharedPersons[diff_row], 12L)
  expect_match(out$NextCheck[diff_row], "No reference spans both occasions")
})

test_that("a difference of changes distinguishes contrast signs from occasion overlap", {
  x <- readRDS(testthat::test_path("fixtures", "jml-one-shared-essay.rds"))
  d <- data.frame(x[1:3], Score = x$r001)
  d$visit <- ifelse(d$Rater %in% c("R4", "R5", "R6"), "post", "pre")
  d$teacher <- rep(c("A", "B", "C"), 2)[match(d$Rater, paste0("R", 1:6))]
  d$group <- ifelse(d$teacher == "A", "trained", "control")
  d$G <- ifelse(d$Person == "P30", 0L, as.integer(d$visit == "post"))
  s <- mfrm_change_design(d, "teacher", "Person", "visit", c("pre", "post"),
                          "group", c("trained", "control"))
  fit <- fit_mfrm(s$data, "ChangeReference", c("ChangeTarget", "Criterion"), "Score",
                  method = "MML", rating_min = 1, rating_max = 5, population_formula = ~ G,
                  person_data = unique(s$data[c("ChangeReference", "G")]), warn_connectivity = FALSE)
  out <- mfrm_change_estimates(fit, s, tolerance = .3, p_adjust = "holm")
  # After dropping P30, post and G coincide. A common post shift cancels
  # only from the difference of changes.
  expect_identical(unique(d$Person[d$G != (d$visit == "post")]), "P30")
  change <- out$Contrast != "difference"
  expect_identical(out$SinglePerson, change)
  expect_true(all(grepl("depends on one person", out$Note[change])))
  expect_true(all(out$SharedReferences == 1L))
  expect_identical(out$SharedPersons[!change], 40L)
  expect_true(all(out$Status == "provided" & out$WithinPersonSupport))
  expect_equal(out$SE, mfrm_contrasts(fit, s$contrasts, "ChangeTarget")$estimates$SE)
})

test_that("a model prediction cannot by itself trigger a dynamic drift screen", {
  d <- expand.grid(Person = seq_len(120), Rater = LETTERS[1:4], Wave = 1:2)
  d <- subset(d, !(Rater == "A" & Wave == 2 | Rater == "D" & Wave == 1))
  strict <- with(d, Rater %in% c("A", "D") | (Rater == "B" & Wave == 2))
  d$Score <- as.integer(d$Person %% 10 < ifelse(strict, 1, 5))
  fit <- function(data, anchors = NULL) fit_mfrm_drift(data, "Person", "Rater", "Wave",
    "Score", model = "RSM", score_levels = 0:1, drift_mode = "independent",
    person_mean = 0, person_sd = 1, anchors = anchors)
  x <- fit(d)
  st <- x$severity_table
  post <- st$WaveIndex == 2L
  expect_identical(x$checks$BridgePersons, 120L)
  expect_true(all(st$AbsZ[post & st$Rater %in% c("A", "D")] > 2))
  expect_identical(st$FlaggedDrift[post], c(NA, TRUE, FALSE, NA))
  expect_identical(x$rater_drift_table$Flagged, st$FlaggedDrift[post])
  expect_identical(x$model_summary$FlaggedRaters, 1L)
  expect_identical(x$model_summary$EvaluatedRaters, 2L)
  ci <- confint(x, parm = "contrasts")
  expect_identical(ci$Observed, c(FALSE, TRUE, TRUE, TRUE))
  expect_identical(ci$BaselineObserved, c(TRUE, TRUE, TRUE, FALSE))
  expect_true(all(is.finite(ci$Lower)))
  p <- plot(x, type = "contrasts")
  expect_identical(p$data$NeedsPrediction, c(TRUE, FALSE, FALSE, TRUE))
  expect_match(p$labels$caption, "Rings mark changes")
  marks <- ggplot2::ggplot_build(p)$data
  rings <- marks[[length(marks)]]
  expect_equal(rings$x, marks[[length(marks) - 1L]]$x)
  expect_equal(rings$alpha, c(1, 0, 0, 1))
  expect_identical(plot(x)$data$NeedsPrediction, !st$Observed)
  expect_false(any(grepl("interpolate", summary(x)$notes)))
  # Saved fits also refresh their screens.
  x$severity_table$FlaggedDrift[] <- TRUE
  expect_identical(as.data.frame(x, component = "severity")$FlaggedDrift, st$FlaggedDrift)
  anchored <- fit(d, data.frame(Facet = "Rater", Level = "D", Anchor = 0))
  expect_identical(anchored$rater_drift_table$Flagged, c(NA, TRUE, FALSE, TRUE))
  expect_identical(plot(anchored, type = "contrasts")$data$NeedsPrediction, c(TRUE, FALSE, FALSE, FALSE))
  expect_identical(confint(anchored, parm = "contrasts")$BaselineAnchored, c(FALSE, FALSE, FALSE, TRUE))
  none <- fit(subset(d, Rater %in% c("A", "D")))
  expect_identical(none$model_summary$EvaluatedRaters, 0L)
  expect_identical(none$model_summary$FlaggedRaters, NA_integer_)
})
