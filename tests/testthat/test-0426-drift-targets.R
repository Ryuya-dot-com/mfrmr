test_that("a planned fixed change uses the joint conditional covariance, even when EB shrinks", {
    set.seed(6200101)
    panel <- expand.grid(Person = 1:96, Rater = c("R1", "R2"), Wave = 1:2)
    first <- with(panel, (Rater == "R1") == (Wave == 1))
    panel$Task <- ifelse(xor(first, panel$Person %% 2 == 0), "A", "B")
    ability <- rnorm(96)[panel$Person]
    severity <- ifelse(first, -.75, .75)
    panel$Score <- simulate_mfrm_ratings(ability - severity, c(-1, 0, 1),
                                        rating_min = 1, uniforms = runif(nrow(panel)))
    contrast <- function(d, waves = c("1", "2"), anchors = NULL) {
        link <- mfrm_change_design(d, "Rater", "Person", "Wave", waves)
        joint <- fit_mfrm(link$data, "ChangeReference", c("ChangeTarget", "Task"),
                          "Score", method = "CML", model = "RSM",
                          rating_min = 1, rating_max = 4, anchors = anchors)
        mfrm_change_estimates(joint, link)
    }
    fixed <- contrast(panel)
    # Independent enumeration of 4^4 responses conditional on each person's total.
    expect_equal(fixed$Estimate[1:2], c(1.1738372724, -1.4880772502), tolerance = 1e-7)
    v <- c(.03938599277, .04607240410)
    expect_equal(fixed$SE^2, c(v, (sum(v) - 2*.01110527861)/4), tolerance = 1e-7)
    expect_true(all(fixed$Status == "provided" & fixed$SharedReferences == 96))
    expect_true(all(fixed$CMLNonExtremeSharedPersons == 93))
    expect_match(fixed$NextCheck[1], "first scores")
    reverse <- contrast(panel, c("2", "1"))
    expect_equal(reverse$Lower, -fixed$Upper, tolerance = 1e-7)
    expect_equal(reverse$Upper, -fixed$Lower, tolerance = 1e-7)

    drift <- function(mode) fit_mfrm_drift(panel, "Person", "Rater", "Wave", "Score",
                                            facets = "Task", model = "RSM",
                                            score_levels = 1:4, drift_mode = mode)
    trajectory <- drift("markov_hetero")
    eb <- confint(trajectory, "contrasts")
    expect_true(all(eb$IntervalBasis == "empirical_bayes" & eb$ChangeIdentified))
    expect_equal(eb$Estimate, confint(trajectory, "contrasts", se_type = "conditional")$Estimate)
    expect_lt(eb$Upper[1], 1.5)
    expect_true(fixed$Lower[1] < 1.5 && fixed$Upper[1] > 1.5)
    expect_output(print(trajectory), "do not forecast")
    expect_true(all(confint(drift("independent"), "contrasts")$IntervalBasis == "independent_normal"))
    expect_true(all(confint(drift("static"), "contrasts")$IntervalBasis == "fixed_zero"))

    # Same ratings, but each rater-wave now has a unique task assignment.
    panel$Task <- ifelse(first, "A", "B")
    expect_warning(alias <- contrast(panel), "rank-deficient")
    expect_true(all(alias$Status[1:2] == "unidentified_contrast" & is.na(alias$Lower[1:2])))
    expect_equal(alias$Status[3], "provided")
    known <- contrast(panel, anchors = data.frame(Facet = "Task", Level = c("A", "B"), Anchor = 0))
    expect_true(all(known$Status == "provided"))
})
