test_that("bridge persons and positive curvature do not resolve rater-by-wave and task aliases", {
    set.seed(326)
    d <- expand.grid(Person = 1:96, Rater = c("R1", "R2"), Wave = 1:2)
    b <- with(d, ifelse((Rater == "R1") == (Wave == 1), -.75, .75))
    d$Task <- ifelse(b < 0, "A", "B")
    d$Score <- simulate_mfrm_ratings(rnorm(96)[d$Person] - b, c(-1, 0, 1), uniforms = runif(nrow(d)))
    crossed <- d
    even <- d$Person %% 2L == 0L
    crossed$Task[even] <- ifelse(d$Task[even] == "A", "B", "A")
    fit <- function(data, model = "RSM", ...)
        fit_mfrm_drift(data, "Person", "Rater", "Wave", "Score", facets = "Task", model = model, ...)

    for (model in c("PCM", "RSM")) {
        expect_warning(x <- fit(d, model), "confound location effects")
        expect_true(x$checks$NumericalReady && x$checks$HyperCurvaturePositive)
        expect_equal(x$checks$BridgePersons, 96)
        expect_equal(x$checks$LocationRank, 4)
        expect_equal(x$checks$LocationColumns, 5)
        expect_equal(x$checks$AliasedChanges, 2)
        expect_false(glance(x)$inference_ready)
        expect_equal(x$model_summary$EvaluatedRaters, 0)
        expect_true(is.na(x$model_summary$FlaggedRaters))
        expect_true(all(is.na(x$rater_drift_table$NetDriftSE)))
        expect_true(all(is.na(x$rater_drift_table$Flagged)))
        for (type in c("total", "conditional")) {
            ci <- confint(x, "contrasts", se_type = type)
            expect_true(all(ci$Observed & ci$BaselineObserved & !ci$ChangeIdentified))
            expect_true(all(is.na(ci$SE) & is.na(ci$Lower) & is.na(ci$Upper)))
            expect_true(all(ci$ChangeReason == "location_confounded"))
            expect_true(all(is.na(confint(x, "facets", se_type = type)$Lower)))
            expect_true(all(is.na(tidy(x, "severity", se_type = type)$std.error)))
            expect_true(anyNA(vcov(x, type)))
        }
        expect_true(all(tidy(x, "facets")$inference_status == "withheld"))
        expect_true(all(is.finite(confint(x, "steps")$Lower)))
        expect_true(all(is.finite(confint(x, "population")$Lower)))
        expect_match(summary(x)$methods_specification, "confound location effects")
        expect_output(print(x), "ChangeIdentified")

        y <- fit(crossed, model)
        expect_equal(y$checks$LocationRank, 5)
        expect_output(print(y), "large fixed change")
        expect_match(summary(y)$methods_specification, "large fixed change")
        expect_true(all(confint(y, "contrasts")$ChangeIdentified))
        expect_true(all(is.finite(confint(y, "contrasts")$Lower)))
        expect_true(all(y$rater_drift_table$Flagged))
        expect_lt(max(abs(y$rater_drift_table$NetDrift - c(1.5, -1.5))), .2)
    }
    expect_true(all(plot(x, type = "contrasts")$data$NeedsPrediction))
    expect_true(all(plot(x, type = "trajectory")$data$NeedsPrediction))
    expect_error(predict(x), "confounded")
    expect_true(all(is.na(x$person_table$FairM_Wave1)))
    # Although neither component is identified, their observed sum is.
    expect_true(all(is.finite(predict(x, d[1:3, ])$ExpectedScore)))
    expect_error(predict(x, crossed[2, ]), "confounded")
    expect_error(predict(x, crossed[2, ], type = "probabilities"), "confounded")
    anchors <- data.frame(Facet = "Task", Level = c("A", "B"), Anchor = 0)
    fixed <- fit(d, anchors = anchors)
    expect_true(all(fixed$rater_drift_table$Flagged))
    expect_true(all(is.finite(confint(fixed, "contrasts")$SE)))
    expect_true(all(tidy(fixed, "facets")$inference_status == "fixed_by_design"))

    stale <- y
    stale$input$location_design <- NULL
    expect_true(all(confint(stale, "contrasts")$ChangeReason == "location_design_unknown"))
    expect_true(all(is.na(confint(stale, "contrasts")$Upper)))
    expect_error(predict(stale), "Refit")
    stale <- x
    stale$severity_table$FlaggedDrift <- FALSE
    stale$severity_table$ChangeSE <- .1
    expect_true(all(is.na(confint(stale, "contrasts")$SE)))
    expect_true(all(is.na(as.data.frame(stale, component = "rater_drift")$Flagged)))
})

test_that("aliases can cancel from changes for only some raters", {
    set.seed(4263)
    d <- expand.grid(Person = 1:60, Rater = c("A", "B", "C"), Wave = 1:2)
    d$Task <- with(d, ifelse(Rater == "C" | (Rater == "A" & Wave == 2), "Y", "X"))
    d$Score <- simulate_mfrm_ratings(rnorm(60)[d$Person], c(-1, 0, 1))
    f <- function(...) fit_mfrm_drift(d, "Person", "Rater", "Wave", "Score",
        facets = "Task", model = "RSM", drift_mode = "independent", ...)
    for (mean in list(NULL, 0)) {
        expect_warning(x <- f(person_mean = mean), "confound location effects")
        ci <- confint(x, "contrasts")
        expect_identical(ci$ChangeIdentified, c(FALSE, TRUE, TRUE))
        expect_identical(is.finite(ci$SE), ci$ChangeIdentified)
        expect_identical(!is.na(x$rater_drift_table$Flagged), ci$ChangeIdentified)
        expect_equal(glance(x)$evaluated_raters, 2)
        expect_true(all(!x$severity_table$SeverityIdentified))
        if (is.null(mean)) {
            expect_false(x$checks$MeanIdentified)
            expect_equal(glance(x)$person_interval_status, "withheld")
            expect_true(is.na(confint(x, "population")$SE[1L]))
        } else expect_true(x$checks$MeanIdentified)
    }
    # A known first severity plus a fixed population mean resolves the alias.
    fixed <- f(person_mean = 0, anchors = data.frame(Facet = "Rater", Level = "A", Anchor = 0))
    expect_true(all(is.finite(confint(fixed, "contrasts")$SE)))
})
