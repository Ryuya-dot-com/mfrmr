test_that("paired MML comparisons align EAP and contrasts by ID on a common scale", {
    d <- load_mfrmr_data("example_core")
    fac <- c("Rater", "Criterion")
    f <- fit_mfrm(d, "Person", fac, "Score", method = "MML", person_score = "WLE")
    t <- fit_mfrm_testlet(d[nrow(d):1, ], "Person", "Rater", fac, "Score",
                          fixed_testlet_variance = 0, verify_quadrature = TRUE,
                          quad_points = tail(f$quadrature_check$orders, 1L))
    t$person <- t$person[rev(seq_len(nrow(t$person))), ]
    t$facets <- t$facets[rev(seq_len(nrow(t$facets))), ]
    w <- list(pair = c(R01 = 1, R02 = -1))
    cmp <- compare_mfrm(f, t, labels = c("Ordinary", "Block"), facet_contrasts = w,
                        se_type = "sandwich", level = .9, tolerance = .3)
    expect_s3_class(cmp, "mfrm_comparison")
    expect_identical(cmp$block_design, summary(t)$block_design)
    expect_identical(cmp$variance_intervals,
                     summary(t, se_type = "sandwich", level = .9)$variance_intervals)
    expect_identical(summary(cmp)$variance_intervals, cmp$variance_intervals)
    expect_output(print(cmp), "90% sandwich intervals")
    expect_identical(compare_mfrm(t, f)$variance_intervals, summary(t)$variance_intervals)
    expect_equal(cmp$table$AIC, anova(f, t)$AIC)
    expect_equal(cmp$table$BIC_N, rep(nrow(f$person), 2))
    expect_equal(cmp$persons$FirstEAP, f$person$EAP)
    expect_equal(cmp$persons$FirstSD, f$person$PosteriorSD)
    expect_lt(max(abs(cmp$persons$Change)), 1e-5)
    expect_lt(max(abs(cmp$facets$Change)), 1e-5)
    expect_null(cmp$classification)
    expect_null(cmp$score_summary$Changed)
    direct <- mfrm_contrasts(f, w, "Rater", se_type = "sandwich", level = .9, tolerance = .3)$estimates
    expect_equal(cmp$contrasts$FirstLower, direct$Lower)
    expect_equal(cmp$contrasts$FirstDecision, direct$Decision)
    expect_equal(cmp$contrasts$SecondSE, direct$SE, tolerance = 1e-5)
    expect_false(cmp$contrasts$DecisionChanged)
    expect_equal(summary(cmp)$score_summary, cmp$score_summary)
    expect_output(print(cmp), "Block minus Ordinary")
    expect_warning(no_test <- compare_mfrm(f, t, nested = TRUE), "zero boundary")
    expect_null(no_test$lrt)

    expect_error(compare_mfrm(f, t, labels = c("a", "a")), "distinct")
    expect_error(compare_mfrm(f, t, cut_scores = c(2, 1)), "increasing")
    expect_error(compare_mfrm(f, t, tolerance = .2), "facet_contrasts")
    expect_error(compare_mfrm(f, t, level = .90), "facet_contrasts")
    expect_error(compare_mfrm(f, f, level = .90), "testlet")
    expect_error(compare_mfrm(f, f, cut_scores = 0), "testlet")
    expect_error(compare_mfrm(t, t), "one additive")
    other <- t
    other$prep$retained_data$Score[1] <- 0.5
    expect_error(compare_mfrm(f, other), "same retained")
    other <- t
    other$fixed_spec$fixed_person_variance <- TRUE
    expect_error(compare_mfrm(f, other), "population")
    other <- t
    other$prep$anchor_map$Rater <- c(R01 = .2)
    expect_error(compare_mfrm(f, other), "anchors")
    other <- t
    other$person$Person[1] <- other$person$Person[2]
    expect_error(compare_mfrm(f, other), "uniquely")
    other <- t
    other$readiness <- list(ready = FALSE, reason_codes = "quadrature_sensitivity_not_stable")
    expect_warning(no <- compare_mfrm(f, other, cut_scores = 0, facet_contrasts = w, tolerance = .3),
                   "quadrature_sensitivity")
    expect_equal(no$classification$Unavailable, nrow(f$person))
    expect_true(all(is.na(no$persons$DecisionChanged)))
    expect_true(is.na(no$contrasts$DecisionChanged))
    expect_true(all(is.na(no$table$DeltaAIC)))
    expect_false(any(no$variance_intervals$Interval))
    expect_identical(no$variance_intervals$Status, c("Inference withheld", "Fixed by constraint"))
    expect_null(summary(no)$table$AIC)

    # Crafted scores for ties, one missing value and two cuts crossed by one person.
    f$person$EAP[] <- t$person$Estimate[] <- -1
    f$person$EAP[2] <- 0
    t$person$Estimate[match(f$person$Person[1:3], t$person$Person)] <- c(1, -1, NA)
    cuts <- c(pass = 0, high = 1)
    res <- compare_mfrm(f, t, cut_scores = cuts)
    expect_identical(res$classification$Label, names(cuts))
    expect_equal(res$classification$Up, c(1, 1))
    expect_equal(res$classification$Down, c(1, 0))
    expect_equal(res$classification$Changed, c(2, 1))
    expect_equal(res$score_summary$Changed, 2)
    expect_equal(res$score_summary$Unavailable, 1)
    expect_equal(res$persons$SecondCategory[1:3], c(3, 1, NA))
    expect_equal(res$persons$DecisionChanged[1:3], c(TRUE, TRUE, NA))
    rev <- compare_mfrm(t, f, cut_scores = cuts)
    expect_equal(rev$classification$Down, res$classification$Up)
    expect_equal(rev$persons$Change[match(res$persons$Person, rev$persons$Person)], -res$persons$Change)
})
