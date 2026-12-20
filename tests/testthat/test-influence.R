influence_data <- expand.grid(Person = sprintf("p%02d", 1:8), Rater = c("a", "b"),
                              Criterion = c("x", "y"), stringsAsFactors = FALSE)
influence_data$Score <- with(influence_data, (as.integer(factor(Person)) +
  as.integer(factor(Rater)) + as.integer(factor(Criterion))) %% 3)
influence_weights <- list(ab = c(a = 1, b = -1), ba = c(b = 1, a = -1))

test_that("shared-person deletions reproduce fresh CML fits and reuse stored intervals", {
  d <- influence_data
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "CML")
  plain <- mfrm_contrasts(fit, influence_weights, "Rater")
  out <- mfrm_contrasts(fit, influence_weights, "Rater", leave_one_out = "shared")
  expect_identical(out[names(plain)], unclass(plain))
  expect_error(summary(plain, type = "influence"), "leave_one_out")
  expect_error(mfrm_contrasts(fit, influence_weights, "Rater", leave_one_out = "response"), "response_id")
  saved <- unserialize(serialize(out, NULL))
  tab <- summary(saved, type = "influence", tolerance = .85)
  expect_equal(nrow(tab), 16L)
  expect_true(all(tab$Comparable & tab$RemovedRows == 4 & tab$RetainedRows == 28))
  expect_true(all(tab$SharedPersons == 7 & tab$MissingStepCategories == 0))
  expect_true(any(tab$DecisionChanged))
  expect_false(any(summary(saved, type = "influence", tolerance = 10)$DecisionChanged))
  expect_equal(tab$Change[1:8], -tab$Change[9:16])
  refit <- fit_mfrm(subset(d, Person != "p01"), "Person", c("Rater", "Criterion"), "Score",
                    method = "CML", rating_min = 0, rating_max = 2)
  ref <- mfrm_contrasts(refit, influence_weights, "Rater", tolerance = .85)$estimates
  cols <- c("Estimate", "SE", "Lower", "Upper", "DecisionReason")
  expect_equal(tab[tab$OmittedPerson == "p01", cols], ref[cols], ignore_attr = TRUE)
})

test_that("responses keep other performances and the original PCM rubric", {
  d <- influence_data
  d$Script <- d$Criterion
  d$Score[d$Person == "p02"] <- 0L
  d$Score[d$Person == "p05"] <- 2L
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML", control = list(quad_points = 81L),
                  model = "PCM", step_facet = "Criterion")
  z <- mfrm_contrasts(fit, influence_weights[1], "Rater", response_id = "Script",
                      leave_one_out = "response", se_type = "sandwich")$influence
  expect_equal(nrow(z), 16L)
  expect_true(all(z$RemovedRows == 2 & z$SharedPersons == 8))
  expect_false(any(z$Status == "refit_error"))
  expect_true(all(z$Level == .95))
  refit <- fit_mfrm(subset(d, Person != "p01" | Script != "x"),
                    "Person", c("Rater", "Criterion"), "Score", method = "MML", control = list(quad_points = 81L),
                    model = "PCM", step_facet = "Criterion", rating_min = 0, rating_max = 2)
  ref <- mfrm_contrasts(refit, influence_weights[1], "Rater", se_type = "sandwich")$estimates
  j <- which(z$OmittedPerson == "p01" & z$OmittedResponse == "x")
  expect_true(z$Comparable[j])
  expect_equal(z$Estimate[j], ref$Estimate, tolerance = 1e-7)
  expect_equal(z$SE[j], ref$SE, tolerance = 1e-7)
  expect_equal(z$Lower[j], ref$Lower, tolerance = 1e-7)
  expect_equal(z$Upper[j], ref$Upper, tolerance = 1e-7)
  fit$encoding$retained_data$Script[1] <- NA
  expect_error(mfrm_contrasts(fit, influence_weights, "Rater", response_id = "Script",
                              leave_one_out = "response"), "complete identifiers")
})

test_that("losing a level and having no shared persons do not imply stability", {
  d <- subset(influence_data, Rater == "a" | Person == "p01")
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "CML")
  x <- mfrm_contrasts(fit, influence_weights[1], "Rater", leave_one_out = "shared", tolerance = .3)
  expect_identical(x$influence$Status, "lost_facet_level")
  expect_true(x$influence$LostDirectOverlap)
  expect_false(x$influence$Comparable)
  expect_true(is.na(x$influence$DecisionChanged))
  d <- subset(influence_data, (Rater == "a") == (Person < "p05"))
  fit <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "CML"))
  x <- mfrm_contrasts(fit, influence_weights[1], "Rater", leave_one_out = "shared", tolerance = .3)
  expect_equal(nrow(x$influence), 0L)
  expect_output(print(x), "no eligible units")
})

test_that("JML deletion removes the omitted benchmark and keeps other fixed abilities", {
  d <- influence_data
  a <- data.frame(Facet = "Person", Level = c("p01", "p04"), Anchor = c(.6, -.6))
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML", anchors = a)
  z <- mfrm_contrasts(f, influence_weights[1], "Rater", leave_one_out = "person")$influence
  expect_equal(nrow(z), 8L)
  g <- fit_mfrm(subset(d, Person != "p01"), "Person", c("Rater", "Criterion"), "Score",
                method = "JML", anchors = a[2, ], rating_min = 0, rating_max = 2)
  ref <- mfrm_contrasts(g, influence_weights[1], "Rater")$estimates
  expect_true(z$Comparable[1])
  expect_equal(z$Estimate[1], ref$Estimate, tolerance = 1e-7)
  expect_equal(z$SE[1], ref$SE, tolerance = 1e-7)
})
