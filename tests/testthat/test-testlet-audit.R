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
