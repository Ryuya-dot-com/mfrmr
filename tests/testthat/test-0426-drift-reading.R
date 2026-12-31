test_that("the alignment screen distinguishes relative changes from a common shift", {
    d <- load_mfrmr_data("example_core")
    facets <- c("Rater", "Criterion")
    a <- fit_mfrm(subset(d, Group == "A"), "Person", facets, "Score")
    b <- fit_mfrm(subset(d, Group == "B"), "Person", facets, "Score")
    screen <- function(other, alignment, ...)
        detect_anchor_drift(list(A = a, B = other), "Rater", alignment = alignment, ...)
    # Translate only the exported locations to check the alignment arithmetic.
    shifted <- b
    j <- which(shifted$facets$Facet == "Rater")
    shifted$facets$Estimate[j] <- shifted$facets$Estimate[j] + 1
    for (method in c("mean", "median")) {
        initial <- screen(b, method)
        moved <- screen(shifted, method)
        expect_equal(moved$table$Drift, initial$table$Drift, tolerance = 1e-10)
        expect_identical(moved$table$Flagged, initial$table$Flagged)
        expect_true(all(!moved$table$Flagged))
        expect_true(all(moved$table$CommonShift == "not_identified"))
        expect_output(print(moved), "removes any common shift")
        expect_match(format_mfrm_table(moved), "common shift")
        legacy <- moved
        legacy$table$CommonShift <- NULL
        expect_match(summary(legacy)$comparison_note, "common shift")
    }
    raw <- screen(shifted, "none")
    expect_equal(raw$table$Drift, screen(b, "none")$table$Drift + 1)
    expect_true(all(raw$table$Flagged & raw$table$CommonShift == "external_origin_required"))
    expect_output(print(raw), "externally established")
    points <- screen(shifted, "mean", independent_waves = FALSE)
    expect_true(all(is.na(points$table$Flagged)))
    expect_true(all(points$table$CommonShift == "not_identified"))

    wave <- subset(d, Group == "B")
    linked <- function(reference = NULL) anchor_to_baseline(wave, a, "Person", facets,
        "Score", anchor_facets = "Criterion", drift_reference = reference)
    untested <- summary(linked())
    expect_identical(untested$drift_summary$N_Screened, 0L)
    expect_true(is.na(untested$drift_summary$N_Flagged))
    tested <- summary(linked(data.frame(Facet = "Criterion", Level = c("Content", "Language"))))
    expect_identical(tested$drift_summary$N_Screened, 2L)
    expect_identical(tested$n_available, sum(tested$drift_summary$N_Screened))
    expect_identical(tested$drift_summary$N_Flagged, 0L)
})

test_that("fitted changes retain artificial wave labels, direction, basis and zero inclusion", {
    d <- load_mfrmr_data("example_core")
    i <- 1L + (as.integer(factor(d$Person)) + as.integer(factor(d$Criterion))) %% 3L
    d$Wave <- factor(i, levels = 1:3, labels = paste("Artificial", 1:3))
    fit <- fit_mfrm_drift(d, "Person", "Rater", "Wave", "Score",
                          facets = "Criterion", model = "RSM", score_levels = 1:4)
    ci <- confint(fit, "contrasts")
    r <- which(ci$Rater == "R01" & ci$Time == "Artificial 3")
    expect_length(r, 1L)
    expect_identical(ci$Baseline[r], "Artificial 1")
    expect_equal(ci$Estimate[r], -.2260877, tolerance = 1e-4)
    expect_lt(ci$Lower[r], 0)
    expect_gt(ci$Upper[r], 0)
    expect_true(ci$IncludesZero[r])
    expect_false(confint(fit, "contrasts", level = .5)$IncludesZero[r])
    expect_output(print(fit), "Lower severity raises expected scores")
    expect_output(print(fit), "Verify actual occasion records")
    p <- plot(fit, "contrasts", palette = "viridis")
    expect_match(p$labels$caption, "Empirical Bayes estimates for fitted waves only")
    expect_equal(as.character(p$data$TimeF), ci$Time)
    expect_true(all(fit$severity_table$ChangeBasis == "empirical_bayes"))
    for (type in c("total", "conditional")) {
        tab <- tidy(fit, se_type = type)
        post <- tab$wave_index > 1L
        expect_equal(tab$change_std.error[post], confint(fit, "contrasts", se_type = type)$SE)
        expect_true(all(is.na(tab$change_std.error[!post])))
        expect_identical(tab$change_basis[post], ci$IntervalBasis)
    }
    # A hold is not an interval that includes zero.
    old <- fit
    old$severity_table$ChangeBasis <- NULL
    old$checks$NumericalReady <- FALSE
    held <- confint(old, "contrasts")
    expect_true(all(is.na(held$IncludesZero)))
    expect_true(all(held$IntervalBasis == "empirical_bayes"))
    expect_true(all(is.na(tidy(old)$change_std.error)))
})

test_that("the baseline sensitivity result is separate from two releases", {
    d <- load_mfrmr_data("example_core")
    a <- data.frame(Facet = "Person", Level = c("P001", "P002"), Anchor = c(-1, 1))
    fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML", anchors = a)
    s <- mfrm_anchor_sensitivity(fit, list(ac = c(Accuracy = 1, Content = -1)), "Criterion")
    expect_identical(s$Scenario, c("baseline", "one_released", "one_released"))
    expect_identical(is.na(s$ReleasedID), s$Scenario == "baseline")
    expect_equal(s$Change, s$Estimate - s$Estimate[1])
})
