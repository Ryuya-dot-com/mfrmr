# Independent RSM likelihood. This uses the reported facet locations and
# thresholds, without the fitted likelihood, quadrature or C++ score code.
.audit_rsm_ll <- function(d, fit, dx, shift = 0) {
    z <- seq(-10, 10, by = dx)
    theta <- fit$population_mean + shift + sqrt(fit$person_variance) * z
    b <- setNames(fit$facets$Estimate, fit$facets$Level)
    cuts <- c(0, cumsum(fit$step_mat[1, ]))
    sum(vapply(split(d, d$Person), function(person) {
        y <- person$Score - 1L
        location <- b[person$Criterion] + b[person$Rater]
        eta <- outer(theta, location, "-")
        norm <- log(1 + exp(eta - cuts[2]) + exp(2 * eta - cuts[3]) + exp(3 * eta - cuts[4]))
        lp <- theta * sum(y) - sum(location * y) - sum(cuts[y + 1L]) - rowSums(norm)
        log(sum(exp(lp) * stats::dnorm(z)) * dx)
    }, numeric(1)))
}

test_that("a capped integration axis needs a distinct check, even if optimization converged", {
    d <- load_mfrmr_data("example_core")
    fit <- function(v) fit_mfrm_testlet(d, testlet = "Rater", facets = c("Rater", "Criterion"),
        fixed_person_variance = v, fixed_testlet_variance = 0, quad_points = 243L)
    valid <- fit(1)
    expect_true(valid$readiness$ready)
    expect_lt(abs(valid$loglik - .audit_rsm_ll(d, valid, .04)), 1e-5)
    bad <- fit(8)
    ll <- .audit_rsm_ll(d, bad, .04)
    expect_lt(abs(ll - .audit_rsm_ll(d, bad, .02)), 1e-8)
    expect_gt(abs(ll - bad$loglik), 1e-4)
    h <- 1e-5
    grad <- (.audit_rsm_ll(d, bad, .04, h) - .audit_rsm_ll(d, bad, .04, -h)) / (2 * h)
    expect_gt(abs(grad), 5e-4)
    expect_gt(bad$checks$LogLikDifference, 1e-4)
    expect_false(bad$checks$QuadratureStable)
    expect_true("quadrature_limit_unresolved" %in% bad$readiness$reason_codes)
    expect_false(summary(bad)$overview$InferenceReady)
    expect_false(any(confint(bad, "variance")$Interval))
    expect_error(predict(bad), "withheld")
})

test_that("fast estimates are diagnostic only and checked batches match single fits", {
    d <- load_mfrmr_data("example_core")
    args <- list(data = d, testlet = "Rater", facets = c("Rater", "Criterion"),
                 fixed_testlet_variance = 0)
    single <- do.call(fit_mfrm_testlet, args)
    expect_identical(single$person$FairM, predict(single, type = "fair_score")$Estimate)
    expect_equal(sum(single$person$FairM > 2), 36)
    args$score_matrix <- cbind(d$Score, d$Score)
    checked <- do.call(mfrm_testlet_batch_fit, args)
    expect_true(checked[[1]]$checks$QuadratureVerified)
    expect_equal(checked[[2]]$person, single$person, tolerance = 1e-7)
    fast <- do.call(mfrm_testlet_batch_fit, c(args, list(verify_quadrature = FALSE)))
    for (f in fast) {
        expect_true(is.finite(f$loglik))
        expect_false(f$checks$QuadratureVerified)
        expect_true(is.na(f$checks$QuadratureStable))
        expect_false(summary(f)$overview$InferenceReady)
        expect_true("quadrature_not_verified" %in% f$readiness$reason_codes)
        expect_false(any(confint(f, "variance")$Interval))
        expect_true(all(is.na(f$facets$ModelSE)))
        expect_error(vcov(f), "unavailable")
        expect_error(predict(f), "withheld")
    }
})

test_that("both calibration paths validate constraints before fitting any column", {
    d <- load_mfrmr_data("example_core")
    d$Task <- ifelse(d$Rater %in% c("R01", "R02"), "A", "B")
    args <- list(data = d, testlet = c("Task", "Rater"), facets = c("Rater", "Criterion"))
    for (batch in c(FALSE, TRUE)) {
        run <- function(...) {
            if (batch) do.call(mfrm_testlet_batch_fit, c(args, list(score_matrix = cbind(d$Score), ...)))
            else do.call(fit_mfrm_testlet, c(args, list(...)))
        }
        for (v in list(-1, c(-1, 0), c(NA_real_, Inf), c(NaN, 0), factor(c("1","2")), NA_real_))
            expect_error(run(fixed_testlet_variance = v), "fixed_testlet_variance")
        expect_error(run(fixed_person_variance = -1), "fixed_person_variance")
        expect_error(run(fixed_population_mean = Inf), "fixed_population_mean")
        expect_error(run(verify_quadrature = NA), "verify_quadrature")
        expect_error(run(inner_quad_points = 2.5), "inner_quad_points")
        expect_error(run(quad_points = 244L), "243")
    }
})

test_that("prediction validates weights without interpreting factor codes or overflowing", {
    d <- load_mfrmr_data("example_core")
    d$W <- 1
    f <- fit_mfrm_testlet(d, testlet = "Rater", facets = c("Rater", "Criterion"),
                          fixed_testlet_variance = 0, weight = "W")
    p <- data.frame(Rater = c("R01", "R02"), Criterion = "Content")
    fair <- function(w) predict(f, reference_plan = transform(p, Weight = w))$Estimate
    expect_error(fair(factor(c("1", "9"))), "Weight")
    expect_equal(fair(c(1e308, 1e308)), fair(c(1, 1)))
    expect_error(predict(f, newdata = transform(d, W = factor(W)), type = "person"), "weight")
    expect_error(predict(f, newdata = transform(d, Score = Inf), type = "person"), "integer")
    unseen <- transform(d[1, ], Person = "new")
    for (id in c(as.character(d$Person[1]), "new")) {
        unseen$Person <- id
        pr <- vapply(1:4, function(y)
            exp(predict(f, newdata = transform(unseen, Score = y),
                        type = "log_predictive")$LogPredictive), numeric(1))
        expect_equal(sum(pr), 1, tolerance = 1e-8)
    }
    expect_error(predict(f, newdata = transform(unseen, W = 2), type = "log_predictive"),
                 "unit weights")
})

test_that("new long panels agree with an independent posterior and predictive integral", {
    d <- load_mfrmr_data("example_core")
    d$Task <- d$Rater
    f <- fit_mfrm_testlet(d, testlet = "Task", facets = c("Rater", "Criterion"),
                          fixed_person_variance = 1, fixed_testlet_variance = 0)
    a <- d[d$Person == "P001", ]
    a$Score <- rep(2:3, 8)
    b <- a[rep(1:16, 10), ]
    b$Person <- "new"
    b$Task <- rep(1:10, each = 16)
    # Zero block variance leaves a one-dimensional integral. Compute the
    # 16 rating probabilities once per ability and take the tenth power.
    z <- seq(-10, 10, by = .01)
    eta <- z + f$population_mean
    beta <- setNames(f$facets$Estimate, f$facets$Level)
    cuts <- c(0, cumsum(f$step_mat[1, ]))
    lp <- stats::dnorm(z, log = TRUE)
    for (i in seq_len(nrow(a))) {
        x <- eta - beta[a$Rater[i]] - beta[a$Criterion[i]]
        mass <- exp(sweep(outer(x, 0:3), 2, cuts))
        lp <- lp + 10 * log(mass[, a$Score[i]] / rowSums(mass))
    }
    w <- exp(lp) / sum(exp(lp))
    mu <- sum(eta * w)
    sd <- sqrt(sum((eta - mu)^2 * w))
    ll <- log(sum(exp(lp)) * .01)
    p <- predict(f, b, type = "person")
    expect_equal(p$Estimate, mu, tolerance = 1e-6)
    expect_equal(p$SD, sd, tolerance = 1e-6)
    expect_lt(abs(p$LogLik - ll), 1e-6)
    expect_lt(abs(predict(f, b, type = "log_predictive")$LogPredictive - ll), 1e-6)
    expect_equal(predict(f, b, type = "fair_score")$Estimate,
                 mfrmr:::.testlet_fair_scores_eval(f, "new", mu, sd)$Estimate, tolerance = 1e-6)
    # For known persons, both terms must use verified integrals.
    past <- d[d$Person == "P001", ]
    b$Person <- "P001"
    joint <- predict(f, rbind(past, b), type = "person")
    first <- predict(f, past, type = "person")
    expect_equal(predict(f, b, type = "log_predictive")$LogPredictive,
                 joint$LogLik - first$LogLik, tolerance = 1e-9)
})

test_that("person and fair score intervals use the requested level together", {
    d <- load_mfrmr_data("example_core")
    for (include in c(TRUE, FALSE)) {
        f <- fit_mfrm_testlet(d, testlet = "Rater", facets = c("Rater", "Criterion"),
                              fixed_testlet_variance = 0, include_fair = include)
        for (level in c(.8, .95)) {
            p <- predict(f, type = "person", ci_level = level)
            expect_equal(p$Lower, p$Estimate - stats::qnorm((1 + level)/2) * p$SD)
            expect_identical("FairLower" %in% names(p), include)
            if (include) {
                fair <- predict(f, type = "fair_score", ci_level = level)
                expect_equal(p$FairLower, fair$Lower)
                expect_equal(p$FairUpper, fair$Upper)
            }
        }
        if (include) {
            plan <- data.frame(Rater = "R01", Criterion = "Content")
            scores <- predict(f, type = "person", reference_plan = plan, ci_level = .8)
            fair <- predict(f, type = "fair_score", reference_plan = plan, ci_level = .8)
            expect_equal(scores$FairM, fair$Estimate)
            expect_equal(scores$FairLower, fair$Lower)
            expect_equal(scores$FairUpper, fair$Upper)
        }
    }
})

test_that("legacy unchecked and self-checked fits cannot supply inference", {
    d <- load_mfrmr_data("example_core")
    args <- c("Rater", "Criterion")
    f <- fit_mfrm_testlet(d, testlet = "Rater", facets = args, fixed_testlet_variance = 0)
    model <- fit_mfrm(d, "Person", args, "Score", method = "MML")
    w <- list(pair = c(R01 = 1, R02 = -1))
    for (cap in c(FALSE, TRUE)) {
        old <- f
        old$checks$QuadratureAuditVersion <- old$checks$QuadratureAtLimit <- NULL
        old$checks$QuadratureVerified <- cap
        if (cap) old$eval_quadrature["ability"] <- old$quadrature["ability"] <- 243L
        s <- summary(old)
        expect_false(s$overview$InferenceReady)
        expect_true(all(is.na(s$steps$ModelSE)))
        expect_true(all(is.na(s$variance_components$ModelSE)))
        expect_true(all(is.na(confint(old, "facets")$SE)))
        expect_true(all(is.na(confint(old, "steps")$SE)))
        expect_false(any(confint(old, "variance")$Interval))
        expect_error(predict(old), "refit")
        expect_error(vcov(old), "unavailable")
        expect_true(all(is.na(coef(old, type = "person"))))
        expect_true(all(is.na(as.data.frame(old, component = "person")$SD)))
        expect_true(is.na(mfrm_contrasts(old, w, "Rater")$estimates$SE))
        expect_identical(anova(old, f)$LRTBasis[2], "inference_not_ready")
        expect_warning(cmp <- compare_mfrm(model, old), "refit")
        expect_true(all(is.na(cmp$persons$SecondEAP)))
    }
    expect_true(summary(f)$overview$InferenceReady)
})

test_that("unresolved prediction axes cannot pass by cancellation or a self-check", {
    run <- mfrmr:::.testlet_prediction_integral
    probe <- function(q) {
        n <- lengths(lapply(q, function(x) x$nodes))
        list(person_eap = n[2] - n[3], person_psd = 1, person_loglik = 0)
    }
    expect_error(run(probe, c(3L, 243L, 243L), c(FALSE, TRUE, TRUE)), "withheld")
    unstable <- function(q) list(person_eap = 0, person_psd = 1, person_loglik = length(q[[1]]$nodes))
    expect_error(run(unstable, c(31L, 3L, 3L), c(TRUE, FALSE, FALSE)), "withheld")
    expect_equal(run(probe, c(3L,3L,3L), rep(FALSE,3))$person_eap, 0)
})
