test_that("CML split tests count informative people and ratings after group selection", {
  d <- load_mfrmr_data("example_core")
  a <- subset(d, Group == "A")
  b <- subset(d, Person == "P031")
  ends <- rbind(transform(b, Person = "X", Score = 1L), transform(b, Person = "Y", Score = 4L))
  padded <- rbind(a, b, ends)
  fit <- function(x) fit_mfrm(x, "Person", c("Rater", "Criterion"), "Score", method = "CML")
  run <- function(f, ...) analyze_dff(f, "Rater", "Group", method = "cml_lrt", purify = TRUE, ...)
  f <- fit(padded)
  one <- run(fit(rbind(a, b)), min_obs = 1L)
  held <- run(f)
  expect_equal(held$loglik_base, one$loglik_base)
  expect_equal(held$table$Contrast, one$table$Contrast)
  for (z in list(one, held, run(f, min_obs = 1L))) {
    expect_true(all(grepl("single_person_group", z$table$InferenceReason)))
    expect_true(all(is.na(z$table[c("SE", "Statistic", "pValue", "pAdj", "Flagged")])))
    expect_false(z$purification$enabled)
    expect_length(z$purification$split_elements, 0L)
    expect_equal(summary(z)$overview$SinglePersonLevels, 4L)
    expect_equal(summary(z)$overview$AdjustmentN, 0L)
  }
  counts <- subset(held$support, Group == "B")
  expect_true(all(counts$Persons == 3L & counts$InformativePersons == 1L))
  expect_true(all(counts$Ratings == 12L & counts$InformativeRatings == 4L))
  expect_true(all(plot(held, type = "review")$data$FocalN == "1/3"))
  err <- tryCatch(run(f, min_obs = 13L), mfrm_dff_no_eligible = identity)
  expect_s3_class(err, "mfrm_dff_no_eligible")
  expect_equal(err$support$InformativePersons, held$support$InformativePersons)
  expect_true(all(err$eligibility$InformativeObsFocal == 4L))
  empty <- run(fit(rbind(a, ends)), min_obs = 1L)
  expect_true(all(grepl("no_informative_person_group", empty$table$InferenceReason)))
  expect_true(all(is.na(empty$table[c("EstRef", "EstFocal", "Contrast")])))

  # Each informative person contributes four ratings per rater.
  two <- fit(rbind(padded, subset(d, Person == "P032")))
  below <- run(two, min_obs = 9L)
  expect_true(all(below$table$InferenceReason == "below_informative_min_obs"))
  expect_true(all(is.na(below$table$pValue)))
  expect_true(all(is.finite(run(two, min_obs = 8L)$table$pValue)))
  three <- run(fit(rbind(a, b, subset(d, Person %in% c("P032", "P033")))))
  expect_true(all(is.finite(three$table$pAdj)))
  expect_equal(summary(three)$overview$SmallGroupLevels, 4L)
  old <- three
  old$table[grepl("^Informative", names(old$table))] <- NULL
  restored <- summary(unserialize(serialize(old, NULL)))
  expect_true(all(is.na(restored$table$pValue)))
  expect_equal(restored$table$Contrast, three$table$Contrast)

  # MML integrates over ability, so endpoint totals still inform its likelihood.
  m <- analyze_dff(f, "Rater", "Group", method = "mml_lrt")
  expect_equal(summary(m)$overview$SinglePersonLevels, 0L)
  expect_true(any(is.finite(m$table$pValue)))

  multi <- padded
  multi$Group[multi$Person %in% head(unique(a$Person), 12L)] <- "C"
  mg <- run(f, data = multi, reference = "C")
  expect_equal(summary(mg)$overview$SinglePersonLevels, 4L)
  expect_true(all(mg$table$InformativeObsMin == 4L))
  expect_true(all(is.na(mg$pairwise[c("SE", "pAdj", "pAdjGlobal", "Flagged")])))
  expect_true(all(is.na(mg$group_estimates$SE)))
  expect_false(mg$purification$enabled)
  expect_true(all(is.finite(run(f, data = multi, reference = "A", focal = "C")$table$pAdj)))

  # X becomes extreme only after omitting C. Z's single rater cannot
  # identify its own split location even with several non-extreme scores.
  selected <- rbind(padded, transform(subset(b, Rater == "R04"), Person = "Z", Score = 1:4))
  j <- which(selected$Person == "X")[1L]
  selected$Group[j] <- "C"
  selected$Score[j] <- 2L
  pair <- run(fit(selected), reference = "A", focal = "B", min_obs = 1L)
  expect_true(all(pair$table$InformativePersonsFocal == 1L))
  expect_true(all(is.na(pair$table$pValue)))
})

test_that("CML split locations need a common scale even with large group counts", {
  d <- load_mfrmr_data("example_core")
  fit <- function(x) fit_mfrm(x, "Person", c("Rater", "Criterion"), "Score", method = "CML")
  run <- function(f, ...) analyze_dff(f, "Rater", "Group", method = "cml_lrt", ...)
  x <- subset(d, (Group == "A" & Rater != "R03") | (Group == "B" & Rater %in% c("R03", "R04")))
  f <- fit(x)
  expect_true(f$readiness$ready)
  for (ref in c("A", "B")) {
    z <- run(f, reference = ref)
    expect_identical(z$table$Level, "R04")
    expect_equal(c(z$table$InformativePersonsRef, z$table$InformativePersonsFocal), c(24, 24))
    expect_match(z$table$InferenceReason, "conditional_location_rank_deficient")
    expect_true(all(is.na(z$table[c("EstRef", "EstFocal", "Contrast", "SE", "pValue")])))
    expect_true(is.na(summary(z)$overview$MaxAbsContrast))
  }
  # Earlier results could keep arbitrary fitted locations after a failed rank check.
  z$table[grepl("^Informative", names(z$table))] <- NULL
  z$table$EstRef <- 4
  z$table$EstFocal <- -6
  z$table$Contrast <- -10
  saved <- unserialize(serialize(z, NULL))
  expect_true(all(is.na(summary(saved)$table[c("EstRef", "EstFocal", "Contrast")])))
  expect_true(all(is.na(plot(saved, type = "review")$data$Est)))
  wf <- step_mfrm_diagnose(mfrm_workflow(x, "Person", c("Rater", "Criterion"), "Score", fit = f),
                           dff_group = "Group", dff_method = "cml_lrt", dff_reference = "B")
  wf$diagnostics$dff <- saved$table
  wf$fit$converged <- FALSE
  restored <- summary(unserialize(serialize(wf, NULL)))$dff
  expect_true(is.na(restored$Contrast))
  expect_match(restored$InferenceReason, "conditional_location_rank_deficient")
  expect_match(restored$InferenceReason, "optimizer_not_converged")

  linked <- fit(rbind(x, subset(d, Person %in% c("P031", "P032", "P033") & Rater %in% c("R01", "R02"))))
  ab <- run(linked)$table
  ba <- run(linked, reference = "B")$table
  expect_true(all(is.finite(ab$pValue)) && "R04" %in% ab$Level)
  expect_equal(ab$Contrast, -ba$Contrast, tolerance = 1e-7)
  expect_equal(ab$SE, ba$SE, tolerance = 1e-7)

  ends <- transform(subset(d, Person %in% c("P031", "P032", "P033")),
                    Person = paste0("X", Person), Score = 1L, Group = "C")
  f <- fit(rbind(d, ends))
  mg <- unserialize(serialize(run(f, reference = "B"), NULL))
  expect_true(all(is.na(mg$group_estimates$Estimate)))
  expect_true(all(is.na(mg$pairwise[c("EstRef", "EstFocal", "Contrast")])))
  expect_true(all(is.na(mg$table$MaxAbsContrast)))
  expect_true(all(is.finite(run(f, reference = "A", focal = "B")$table$pValue)))

  # The omnibus table can be the only surviving record of the failure.
  mg$table[grepl("^Informative", names(mg$table))] <- NULL
  mg$table$MaxAbsContrast <- 10
  mg$table$MaxPair <- "B - A"
  mg$pairwise$InferenceReason <- NULL
  mg$pairwise$EstRef <- mg$pairwise$EstFocal <- mg$pairwise$Contrast <- 10
  mg$group_estimates$Estimate <- 10
  old <- summary(unserialize(serialize(mg, NULL)))
  expect_true(all(is.na(old$table[c("MaxAbsContrast", "MaxPair")])))
  expect_true(all(is.na(old$group_estimates$Estimate)))
  expect_true(all(is.na(old$pairwise[c("EstRef", "EstFocal", "Contrast")])))
  expect_true(is.na(old$overview$MaxAbsContrast))
})

test_that("DFF omits numeric NaN but retains the group named NaN", {
  d <- load_mfrmr_data("example_core")
  d$G <- as.numeric(d$Group == "B")
  missing <- match(d$Person, unique(d$Person)) %% 3L == 0L
  d$G[missing] <- NaN
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  x <- analyze_dff(f, "Rater", "G")
  expect_identical(x$groups, c("0", "1"))
  expect_identical(x$row_usage$Usage == "missing_group", missing)
  expect_true(all(is.na(x$row_usage$Group[missing])))
  d$G[missing] <- NA_real_
  y <- analyze_dff(f, "Rater", "G", data = d[nrow(d):1, ])
  expect_identical(x$row_usage, y$row_usage)
  expect_equal(x$table, y$table)
  d$G <- as.character(d$G)
  d$G[missing] <- "NaN"
  z <- analyze_dff(f, "Rater", "G", data = d)
  expect_identical(z$groups, c("0", "1", "NaN"))
  expect_true(all(z$table$df == 2L & is.finite(z$table$pValue)))
})

test_that("CML shows when endpoint-only panels reverse the retained-rating BIC order", {
  d <- load_mfrmr_data("example_core")
  d$Score[head(which(d$Criterion == "Content" & d$Score == 2L), 29L)] <- 1L
  ends <- subset(d, Person %in% head(unique(d$Person), 14L))
  ends$Person <- paste0("X", ends$Person)
  ends$Score <- ifelse(ends$Person %in% head(unique(ends$Person), 7L), 1L, 4L)
  fit <- function(x, ...) fit_mfrm(x, "Person", c("Rater", "Criterion"), "Score", method = "CML", ...)
  r <- fit(d)
  p <- fit(d, model = "PCM", step_facet = "Criterion")
  expect_no_warning(before <- compare_mfrm(r, p, nested = TRUE))
  x <- rbind(d, ends)
  re <- fit(x)
  pe <- fit(x, model = "PCM", step_facet = "Criterion")
  expect_warning(after <- compare_mfrm(re, pe, nested = TRUE), "CML BIC ordering")
  expect_warning(b <- BIC(re, pe), "CML BIC ordering")
  t <- after$table
  expect_equal(b$BIC, t$BIC)
  expect_equal(BIC(re), BIC(logLik(re)))
  expect_equal(t$BIC, -2 * t$LogLik + log(nrow(x)) * t$FreeParams)
  expect_equal(after$lrt$ChiSq, before$lrt$ChiSq)
  expect_true(diff(before$table$BIC) < 0 && diff(t$BIC) > 0)
  expect_true(all(t$InformativePersons == 48L & t$InformativeRatings == 768L))
  expect_true(all(t$ExcludedPersons == 14L & t$ExcludedRatings == 224L))
  expect_equal(t$BICInformativeRatings, before$table$BIC)
  expect_equal(t$BICInformativePersons, -2 * t$LogLik + log(48) * t$FreeParams)
  expect_equal(t$DeltaBICInformativeRatings, before$table$DeltaBIC)
  expect_equal(summary(re)$overview$InformativeRatings, 768L)
  expect_no_warning(reversed <- compare_mfrm(pe, re, warn_constraints = FALSE))
  expect_match(summary(unserialize(serialize(reversed, NULL)))$comparison_note, "CML BIC ordering")
  mixed <- compare_mfrm(r, pe, warn_constraints = FALSE)
  expect_true(all(is.na(mixed$table$DeltaBICInformativeRatings)))
  expect_false("BICInformativePersons" %in% names(summary(mixed)$table))
})
