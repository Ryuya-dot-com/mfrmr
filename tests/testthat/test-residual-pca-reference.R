test_that("the reference retains incomplete assignments and reports each PCA separately", {
  f <- readRDS(system.file("examples", "operational-mml.rds", package = "mfrmr"))$fit
  expect_null(diagnose_mfrm(f)$pca_reference)
  set.seed(416)
  state <- .Random.seed
  expect_warning(z <- diagnose_mfrm(f, "both", pca_reps = 33L, pca_seed = 11L),
                 "Some residual PCAs")
  expect_identical(.Random.seed, state)
  z <- unserialize(serialize(z, NULL))
  tab <- summary(z)$pca_reference
  expect_identical(tab, z$pca_reference$summary)
  expect_identical(tab$Facet, c("", "Rater", "Criterion"))
  expect_true(all(tab$Requested == 33 & tab$Attempted == 33))
  expect_true(all(tab$Converged >= tab$Ready & tab$Ready >= tab$Usable))
  expect_true(all(is.na(tab$Eigenvalue[1:2]) & is.na(tab$UpperTail[1:2])))
  expect_true(all(nzchar(tab$Reason[1:2]) & tab$Usable[1:2] == 0))
  r <- z$pca_reference$replicates
  expect_equal(nrow(r), 99L)
  expect_true(all(nzchar(r$Reason[is.na(r$Eigenvalue)])))
  x <- r$Eigenvalue[r$Facet == "Criterion"]
  expect_equal(tab$Usable[3], 33L)
  expect_true(is.na(tab$Upper95[3]))
  expect_match(tab$Reason[3], "2000 usable")
  expect_equal(tab$Median[3], median(x))
  expect_equal(tab$UpperTail[3], (sum(x >= tab$Eigenvalue[3]) + 1) / 34)
  pc <- z$residual_pca_by_facet$Criterion$pca
  expect_equal(tab$Eigenvalue[3], pc$values[1])
  expect_equal(pc$contribution[, 1], 100 * pc$loadings[, 1]^2 / pc$values[1])
  expect_equal(unname(colSums(pc$contribution)), rep(100, ncol(pc$loadings)))
  p <- plot(z, facet = "Criterion", type = "residual_pca")
  expect_null(p$labels$title)
  expect_null(p$labels$subtitle)
  expect_null(p$labels$caption)
  expect_true(any(grepl("33/33 usable", attr(p, "mfrm_notes"))))
  noted <- plot(z, facet = "Criterion", type = "residual_pca", show_notes = TRUE)
  expect_match(noted$labels$caption, "33/33 usable")
  custom <- p + ggplot2::labs(title = "Ratings", subtitle = "Criteria", caption = "Study 1")
  expect_identical(custom$labels$title, "Ratings")
  expect_identical(custom$labels$subtitle, "Criteria")
  expect_identical(custom$labels$caption, "Study 1")
  expect_identical(custom$data, p$data)
  expect_identical(attr(custom, "mfrm_notes"), attr(p, "mfrm_notes"))
  expect_equal(p$data$Contribution, unname(pc$contribution[, 1]))
  expect_output(print(summary(z)), "First residual eigenvalue")
})

test_that("PCM reference matches explicit refits with unequal rubrics and WLE", {
  set.seed(441)
  d <- expand.grid(Person = 1:60, Item = letters[1:4])
  d$Score <- sample(1:3, nrow(d), TRUE)
  d$Score[d$Item == "a" & d$Score == 3] <- 2
  d$Score[1:3] <- NA
  rubric <- data.frame(Level = letters[1:4], Min = 1, Max = c(2, 3, 3, 3))
  calibrate <- function(data) suppressWarnings(fit_mfrm(
    data, "Person", "Item", "Score", method = "MML", model = "PCM",
    step_facet = "Item", category_support = rubric, rating_min = 1, rating_max = 3,
    person_score = "WLE", population_sd = 1,
    control = list(quad_points = 31L, mml_integration = "fixed")))
  f <- calibrate(d)
  expect_warning(z <- diagnose_mfrm(f, pca_reps = 3L, pca_seed = 8L), "at least 2000")
  expect_identical(z$residual_pca_mode, "facet")
  y <- simulate(f, 3L, seed = 8L, ability = "population")
  expect_equal(nrow(y), nrow(d) - 3L)
  direct <- vapply(y, function(x) {
    d <- f$encoding$retained_data
    d$Score <- x
    diagnose_mfrm(calibrate(d), "facet")$residual_pca_by_facet$Item$pca$values[1]
  }, numeric(1))
  expect_equal(z$pca_reference$replicates$Eigenvalue, unname(direct), tolerance = 1e-8)
  expect_true(is.na(z$pca_reference$summary$Upper95))
  expect_true(is.finite(z$pca_reference$summary$UpperTail))
})

test_that("unsupported reference requests preserve observed diagnostics", {
  f <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))$fit
  expect_warning(z <- diagnose_mfrm(f, "overall", pca_reps = 20L), "requires an additive MML")
  expect_identical(z$residual_pca_overall, diagnose_mfrm(f, "overall")$residual_pca_overall)
  expect_equal(z$pca_reference$summary$Attempted, 0L)
  expect_match(z$pca_reference$summary$Reason, "MML")
  expect_true(is.na(z$pca_reference$summary$UpperTail))
  expect_error(diagnose_mfrm(f, "none", pca_reps = 1), "residual_pca")
  expect_error(diagnose_mfrm(f, pca_reps = 1.5), "pca_reps")
  expect_error(diagnose_mfrm(f, pca_seed = NA), "pca_seed")
  z$pca_reference <- z$residual_pca_overall$pca$contribution <- NULL
  expect_null(summary(z)$pca_reference)
  expect_null(plot(z, type = "residual_pca")$data$Contribution)
})

test_that("simulated PCM panels can converge with unobserved categories", {
  d <- expand.grid(Person = 1:7, Item = letters[1:3])
  d$Score <- rep(0:2, 7)
  f <- suppressWarnings(fit_mfrm(d, "Person", "Item", "Score", method = "MML",
    model = "PCM", step_facet = "Item", population_sd = 1,
    control = list(quad_points = 31L, mml_integration = "fixed")))
  expect_warning(z <- diagnose_mfrm(f, pca_reps = 33, pca_seed = 159), "Some residual PCAs")
  tab <- z$pca_reference$summary
  x <- z$pca_reference$replicates
  expect_true(any(grepl("unobserved_step_category", x$Reason)))
  expect_true(tab$Ready < tab$Attempted)
  expect_equal(sum(x$Ready), tab$Ready)
  expect_true(all(is.na(x$Eigenvalue[!x$Ready])))
  v <- x$Eigenvalue[is.finite(x$Eigenvalue)]
  expect_equal(length(v), tab$Usable)
  expect_equal(tab$UpperTail, (sum(v >= tab$Eigenvalue) + 1) / (length(v) + 1))
})

test_that("paired gaps weight performances equally and cross all distinct raters", {
  d <- expand.grid(Person = 1:5, Task = 1:2, Rater = 1:3, Criterion = c("a", "b"))
  d <- subset(d, Rater < 3 | Person < 3)
  d <- subset(d, !(Person == 5 & Rater == 2 & Criterion == "b"))
  d$y <- seq_len(nrow(d)) %% 4
  enc <- list(retained_data = d, weight = rep(1, nrow(d)), person_col = "Person",
              base_facets = c("Rater", "Criterion", "Task"))
  plan <- function(e) .mfrm_pair_design(e, "Rater", "Criterion", NULL)
  z <- sin(seq_len(nrow(d)))
  result <- .mfrm_paired_residuals(plan(enc), z, d$y, TRUE)
  r <- result$residual_pairs
  expect_equal(r$MatchedPersons, 4)
  expect_equal(r$MatchedUnits, 8)
  expect_equal(r$SamePairs, 20)
  expect_equal(r$OtherPairs, 32)
  # Independently enumerate all ordered pairs, replicating rows to equalize unit weights.
  d$z <- z
  ab <- merge(subset(d, Criterion == "a"), subset(d, Criterion == "b"),
              by = c("Person", "Task", "Rater"))
  j <- merge(ab, ab, by = c("Person", "Task"))
  j <- subset(j, Person < 5)
  same <- subset(j, Rater.x == Rater.y)
  other <- subset(j, Rater.x != Rater.y)
  weighted <- function(data, n) {
    i <- rep(seq_len(nrow(data)), n)
    cor(data$z.x.x[i], data$z.y.y[i])
  }
  expect_equal(r$SameRater, weighted(same, ifelse(same$Person < 3, 2, 3)))
  expect_equal(r$OtherRater, weighted(other, ifelse(other$Person < 3, 1, 3)))
  expect_equal(result$residual_gap$Gap, r$SameRater - r$OtherRater)
  enc$retained_data <- rbind(enc$retained_data, enc$retained_data[1, ])
  enc$weight <- c(enc$weight, 1)
  p <- plan(enc)
  changed <- .mfrm_paired_residuals(p, c(z, z[1]), c(d$y, d$y[1]), TRUE)$residual_pairs
  expect_equal(changed$RepeatedUnits, 1)
  expect_equal(changed$MatchedUnits, 7)
  enc$base_facets <- c("Rater", "Criterion")
  none <- .mfrm_paired_residuals(plan(enc), c(z, z[1]), c(d$y, d$y[1]), TRUE)
  expect_true(is.na(none$residual_gap$Gap))
  expect_equal(none$residual_pairs$MatchedPersons, 0)
  expect_equal(.mfrm_pair_design(enc, "Rater", "Criterion", "Task"), p)
})

test_that("PCA and paired residuals use identical simulations without changing previous results", {
  skip_on_cran()
  f <- readRDS(system.file("examples", "operational-mml.rds", package = "mfrmr"))$fit
  expect_warning(d <- diagnose_mfrm(f, "both", pca_reps = 19L, pca_seed = 11L,
    rater_facet = "Rater", criterion_facet = "Criterion"), "Some residual PCAs")
  expect_warning(plain <- diagnose_mfrm(f, "both", pca_reps = 19L, pca_seed = 11L), "Some residual PCAs")
  expect_identical(d$pca_reference, plain$pca_reference)
  s <- summary(unserialize(serialize(d, NULL)))$rating_patterns
  expect_null(s$plan)
  expect_identical(s, summary(d, rater_facet = "Rater", criterion_facet = "Criterion")$rating_patterns)
  obs <- summary(plain, rater_facet = "Rater", criterion_facet = "Criterion")$rating_patterns
  expect_identical(s$residual_pairs, obs$residual_pairs)
  expect_null(obs$gap_replicates)
  expect_equal(s$residual_gap$Gap, mean(s$residual_pairs$Gap))
  expect_equal(s$residual_gap$Usable, 19L)
  expect_true(is.na(s$residual_gap$Upper95))
  expect_equal(s$residual_gap$UpperTail, (1 + sum(s$gap_replicates$Gap >= s$residual_gap$Gap)) / 20)
  expect_output(print(summary(d)), "Matched residual correlations")
  expect_null(summary(d, unit = "Study")$rating_patterns$gap_replicates)
  d_no_crit <- diagnose_mfrm(f, rater_facet = "Rater")
  expect_null(d_no_crit$rating_patterns$criterion_facet)
  expect_true(nrow(d_no_crit$rating_patterns$by_rater) > 0L)
  expect_null(d_no_crit$rating_patterns$residual_pairs)
  d$fit$converged <- FALSE
  held <- summary(d)$rating_patterns
  expect_true(all(held$residual_pairs$Status == "review_required"))
  expect_true(is.na(held$residual_gap$Gap))
  expect_null(held$gap_replicates)
})
