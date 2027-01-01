test_that("declared dependence follows local tests, group refits and exported tables", {
  d <- load_mfrmr_data("example_core")
  names(d)[names(d) == "Criterion"] <- "Task"
  run <- function(k) {
    x <- if (k==1) d else do.call(rbind, lapply(seq_len(k), function(i)
      transform(d, Criterion = paste0("C", i))))
    fs <- if (k==1) c("Rater","Task") else c("Rater","Task","Criterion")
    records <- list(plan=x[c("Person",fs)], rater="Rater", missing="none", sharing="random",
                    dependence=if (k==1) "independent" else "halo")
    wf <- mfrm_workflow(x, "Person", fs, "Score", rating_min=1, rating_max=4)
    step_mfrm_measure(wf, method="JML", rating_records=records)
  }
  extract <- function(w) {
    tabs <- export_facets_tables(w$fit, format="list", interaction_facets=c("Rater","Task"))
    y <- tabs[[3L]]
    y[y[["Target element"]]=="R04" & y[["Context 1"]]=="Content" & y[["Context 2"]]=="Language", ]
  }
  one <- run(1)
  eight <- run(8)
  a <- extract(one)
  b <- extract(eight)
  expect_equal(a[["Target Contrast"]], -.3570739, tolerance=1e-6)
  expect_equal(a[["Target Contrast"]], b[["Target Contrast"]], tolerance=1e-6)
  expect_equal(a[["pAdj (holm)"]], 1)
  expect_true(is.na(b[["pAdj (holm)"]]) && is.na(b[["Joint S.E."]]))
  expect_match(b$Reason,"local_dependence")
  z <- step_mfrm_diagnose(eight, readiness_scope="partial")
  expect_true(all(is.na(z$diagnostics$bias$pairwise$pAdj)))
  expect_true(all(is.na(z$diagnostics$bias$table$Lower95)))
  expect_true(all(z$diagnostics$bias$pairwise$NTested==0))
  report <- render_mfrm_report(unserialize(serialize(z,NULL)),include_rater_cards=FALSE)
  expect_match(report,"local_dependence")
  expect_false(grepl("R04.*Content.*Language.*-0[.]357.*0[.]007", report))
  expect_true(all(is.finite(estimate_bias(one$fit)$pairwise$pAdj)))
})

test_that("model and sandwich precision cannot certify duplicated evidence", {
  d <- subset(load_mfrmr_data("example_core"), Criterion=="Accuracy")
  x <- do.call(rbind,lapply(1:4,function(j) transform(d,Criterion=paste0("C",j))))
  x$Group <- ifelse(as.integer(factor(x$Person)) %% 2 == 0,"A","B")
  f <- fit_mfrm(x,"Person",c("Rater","Criterion"),"Score",
                bias_facets=c("Rater","Criterion"),rating_records=list(dependence="halo"))
  expect_true(NROW(f$local_bias)>0 && all(is.na(f$local_bias$pValue)))
  for (type in c("model","sandwich")) {
    m <- mfrm_contrasts(f,list(R04_R02=c(R04=1,R02=-1)), "Rater",
                        tolerance=.30,se_type=type, readiness_scope="partial")
    s <- summary(m)
    expect_equal(s$Estimate,.6068175,tolerance=1e-6)
    expect_exact(s$Decision,"hold")
    expect_exact(s$Status,"local_dependence")
    expect_flag(is.na(s$SE) && is.na(s$Lower) && is.na(s$Upper))
    expect_flag(all(is.na(confint(f,se_type=type))))
    expect_error(vcov(f,se_type=type),"local_dependence")
  }
  expect_true(all(is.na(tidy(f)$std.error)))
  expect_true(all(is.na(analyze_dff(f, "Rater", "Group",method="mml_lrt")$table$pAdj)))
  expect_warning(j <- estimate_bias(f, "Rater","Criterion",method="joint"),"Nested LRT")
  expect_true(all(is.na(j$table$pAdj)))
  expect_true(NROW(j$joint_fit$interactions)>0 && all(is.na(j$joint_fit$interactions$pValue)))
  cmp <- mfrm_plan_comparison(f)
  expect_true(all(is.na(cmp$comparison$Phi) & cmp$comparison$DStudyStatus=="local_dependence"))
  expect_true(all(is.finite(cmp$comparison$LatentSE)))
})

test_that("a D-study cannot turn selected rows into a recommendation, in either order", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  x <- d[abs(d$Score - ave(d$Score,d$Person)) < 1.5, ]
  rec <- list(plan=d[c("Person",fs)],rater="Rater",dependence="independent",
              sharing="random",missing="score")
  prep <- mfrm_workflow(x,"Person",fs,"Score")
  before <- step_mfrm_gtheory(prep)
  target <- function(w) min(w$gtheory$recommended_for_phi$TotalRatingsPerPerson)
  expect_equal(target(before),6)
  held <- step_mfrm_measure(before,rating_records=rec)
  expect_null(held$gtheory)
  expect_match(held$gtheory_reason,"score_dependent_missing")
  bad <- mfrm_analysis(x,"Person",fs,"Score",measure=list(rating_records=rec))
  expect_null(bad$gtheory)
  expect_match(summary(bad)$gtheory_reason,"score_dependent_missing")
  expect_error(mfrm_d_study(bad), "score_dependent_missing")
  expect_false(grepl("For the Phi target",render_mfrm_report(bad)))
  expect_null(step_mfrm_gtheory(bad,g_data=x[nrow(x):1,])$gtheory)
  bad$gtheory <- before$gtheory
  expect_true(is.na(glance(unserialize(serialize(bad,NULL)))$phi_coef))
  ok <- step_mfrm_gtheory(bad,g_data=d)
  expect_equal(target(ok),12)
  expect_equal(subset(tidy(ok,"d_study"), Rater==3 & Criterion==2)$Phi,.7305753,tolerance=1e-6)
  expect_identical(glance(ok)$person_interval_status,"withheld")
  independent <- transform(d,Person=paste0("pilot-",Person))
  expect_equal(target(step_mfrm_gtheory(held,g_data=independent)),12)
  expect_equal(target(step_mfrm_gtheory(step_mfrm_measure(prep,
    rating_records=utils::modifyList(rec,list(missing="random"))))),6)
})

test_that("cell checks distinguish close numeric IDs, missing values and separators", {
  x <- data.frame(p = c(1, 1, 1 + 1e-15, 1, NA, NaN, NA, 1),
                  a = c("A:B", "A", "A", "A", "A", "A", "A", "A:B"),
                  b = factor(c("C", "B:C", "B:C", NA, NA, NA, NA, "C")))
  expect_identical(mfrmr:::.mfrm_cell_duplicates(x), duplicated(x))
  expect_identical(mfrmr:::.mfrm_cell_duplicates(x, TRUE),
                   duplicated(x) | duplicated(x, fromLast = TRUE))
})

test_that("adjacent predictions agree with separate rows under changing slopes and support", {
  eta <- c(rep(.2, 6), Inf, Inf, -Inf, NA, 0, 0)
  a <- c(1, 1, 2, 2, 2, rep(1, 7))
  g <- c(0L, 0L, 0L, 0L, rep(1L, 6), 2L, 2L)
  theta <- seq_along(eta) / 10
  steps <- rbind(c(0, .1, -.2), c(Inf, 0, .4), rep(Inf, 3))
  for (ability_only in c(FALSE, TRUE)) {
    predict_at <- function(i) mfrmr:::mfrm_cpp_row_predictions(
      eta[i], steps, g[i], c(0L, 1L, 0L), rep(2L, 3), 1,
      a[i], theta[i], eta[i] - theta[i], ability_only)
    rows <- seq_along(eta)
    single <- lapply(rows, predict_at)
    batch <- predict_at(rows)
    expect_exact(batch$probs, do.call(rbind, lapply(single, `[[`, "probs")))
    for (name in c("expected", "variance"))
      expect_exact(batch[[name]], vapply(single, `[[`, 0, name))
  }
})

test_that("rater links preserve the first occasion beyond the integer product limit", {
  enc <- list(person0 = c(49999L, 0L, 1L, 49999L, 1L), person_levels = 1:50000,
              facet_levels = list(1:50000), facet_mat0 = matrix(c(49999L, 49999L, 0L, 49999L, 0L)))
  expected <- !duplicated(data.frame(person = enc$person0, rater = enc$facet_mat0[, 1L]))
  expect_identical(mfrmr:::.mfrm_distinct_links(enc, 1L), expected)
})

test_that("stable integration reuses only an audit made for this fit", {
  fit <- make_core_mml()
  expect_true(fit$quadrature_check$stable)
  expect_identical(fit$readiness, mfrmr:::.mfrm_readiness(fit))
  held <- fit
  held$converged <- FALSE
  checked <- mfrmr:::.mfrm_eval_quad_step(fit, held, 31L, 63L, FALSE)
  expect_false(checked$readiness$ready)
  expect_identical(checked$readiness, mfrmr:::.mfrm_readiness(checked))
  expect_true("quadrature_sensitivity_not_stable" %in% checked$readiness$reason_codes)
})

test_that("nested and replicated assignments preserve Henderson moment equations", {
  d <- expand.grid(Person = 1:5, Rater = 1:3, Task = 1:2)
  d$Score <- with(d, Person + .5 * Rater + Task + sin(Person * Rater * Task))
  for (repeated in c(FALSE, TRUE)) {
    x <- d[-c(1L, 4L), ]
    if (repeated) x <- rbind(x, transform(x[1:3, ], Score = Score + .25))
    x <- x[rev(seq_len(nrow(x))), ]
    fit <- mfrm_g_study(x, "Score", facets = c("Rater", "Task"), method = "urgenova",
                        nesting = c(Rater = "Task"))
    # Each nested term includes the parent's indicator. Build the centered
    # projections directly, without the fitted model's subset and cell codes.
    equal <- function(x) outer(x, x, "==") * 1
    p <- equal(x$Person)
    tsk <- equal(x$Task)
    rt <- equal(x$Rater) * tsk
    cells <- list(p, tsk, p * tsk, rt, p * rt)
    if (repeated) cells[[6L]] <- diag(nrow(x))
    forms <- lapply(cells, function(c) c / rowSums(c) - 1 / nrow(x))
    m <- length(cells)
    k <- vapply(cells, function(z) vapply(forms, function(a) sum(a * z), numeric(1)), numeric(m))
    y <- vapply(forms, function(a) sum(x$Score * (a %*% x$Score)), numeric(1))
    expect_equal(fit$variance_components$RawEstimate, solve(k, y), tolerance = 1e-10)
    expect_exact(fit$has_replicates, repeated)
    expect_exact(summary(unserialize(serialize(fit, NULL))), summary(fit))
  }
})

test_that("repeated adaptive panels preserve the full likelihood and step information", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Person == "P002"] <- rev(d$Score[d$Person == "P001"])
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                  control = list(mml_integration = "adaptive", quad_points = 31L))
  enc <- fit$encoding
  ctrl <- fit$control
  ctrl$warm_init <- NULL
  a <- mfrm_cpp_fast_fit_spec(enc, ctrl)
  expect_true(a$converged)
  # Encode the ordinary centered thresholds as a general linear map.
  enc$has_custom_step_map <- TRUE
  enc$custom_step_q <- 2L
  enc$custom_step_d0 <- numeric(3)
  enc$custom_step_fixed <- integer(3)
  enc$custom_step_B <- rbind(diag(2), c(-1, -1))
  b <- mfrm_cpp_fast_fit_spec(enc, ctrl)
  expect_true(identical(a, b, num.eq = FALSE, single.NA = FALSE))
  # At the same calibration, reintegrate independently for each person.
  ctrl$posterior_only <- TRUE
  ctrl$warm_init <- a$xi_est
  post <- mfrm_cpp_fast_fit_spec(enc, ctrl)
  expect_identical(post$EAP, a$person_eap)
  expect_identical(post$PosteriorSD, a$person_psd)
})

test_that("matching testlet ratings share only the same ordered design and scores", {
  d <- expand.grid(Criterion = 1:4, Rater = 1:2, Person = 1:8)
  d$Score <- (d$Person + d$Criterion) %% 4L
  d$Score[2] <- 1L
  a <- .testlet_prepare_data(d, testlet = "Rater", facets = c("Rater", "Criterion"),
                             model = "PCM", step_facet = "Criterion")
  # Give each rating a distinct design index to force separate integration.
  b <- a
  i <- a$csr$entry_design + 1L
  b$design_X <- a$design_X[i, , drop = FALSE]
  b$design_offset <- a$design_offset[i]
  b$design_step_group <- a$design_step_group[i]
  b$csr$entry_design <- seq_along(i) - 1L
  lay <- .testlet_param_layout(a)
  x <- seq(-.4, .6, length.out = lay$n_par)
  x[c(lay$idx_vth, lay$idx_v1)] <- c(.7, .35)
  rules <- lapply(list(q0 = 9L, q1 = 15L, q2 = 3L), .testlet_gauss_hermite)
  expect_identical(.testlet_eval_objective(a, lay, x, rules),
                   .testlet_eval_objective(b, lay, x, rules))
})

test_that("a zero-weight duplicate preserves fixed RSM, PCM and GPCM scores, gradients and information", {
  d <- load_mfrmr_data("example_core")[-1L, ]
  for (model in c("RSM", "PCM", "GPCM")) {
    fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    model = model, step_facet = if (model != "RSM") "Criterion",
                    slope_facet = if (model == "GPCM") "Criterion",
                    control = list(mml_integration = "fixed", quad_points = 31L))
    e <- fit$encoding
    a <- mfrm_cpp_fast_fit_spec(e, fit$control)
    expect_flag(a$converged)
    # The extra row forces single-row accumulation for unit slopes.
    for (v in c("score0", "person0", "step_group0")) e[[v]] <- c(e[[v]], e[[v]][1L])
    e$facet_mat0 <- rbind(e$facet_mat0, e$facet_mat0[1L, , drop = FALSE])
    e$weight <- c(e$weight, 0)
    e$n_obs <- e$n_obs + 1L
    b <- mfrm_cpp_fast_fit_spec(e, fit$control)
    fields <- c("converged", "iterations", "loglik", "max_abs_grad", "person_eap",
                "person_psd", "xi_est", "xi_info", "xi_cov_model", "xi_cov_sandwich")
    expect_true(all(fields %in% names(a)) && all(fields %in% names(b)) &&
                  identical(a[fields], b[fields], num.eq = FALSE, single.NA = FALSE), info = model)
  }
})

test_that("short adaptive scales agree with the general step map for both slope formulas", {
  d <- load_mfrmr_data("example_core")
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                  model = "GMFRM", step_facet = "Criterion", slope_facet = "Rater",
                  control = list(mml_integration = "fixed", quad_points = 31L))
  ctrl <- fit$control
  ctrl$warm_init <- NULL
  ctrl$adaptive_quad <- TRUE
  ctrl$quad_points <- 9L
  for (k in 2:5) {
    enc <- fit$encoding
    enc$slope_formula <- k %% 2L
    enc$n_cat <- enc$rating_max <- k
    enc$step_cat_max[] <- k - 1L
    set.seed(2900 + k)
    z <- rnorm(enc$n_person)[enc$person0 + 1L] + rnorm(enc$n_obs)
    enc$score0 <- as.integer(floor(k * pnorm(z / 1.8)))
    enc$weight <- rep_len(c(.5, 1, 1.5), enc$n_obs)
    a <- mfrm_cpp_fast_fit_spec(enc, ctrl)
    g <- enc$n_step_groups
    # Explicitly map each criterion's last threshold to the negative sum.
    enc$has_custom_step_map <- TRUE
    enc$custom_step_q <- g * (k - 2L)
    enc$custom_step_d0 <- numeric(g * (k - 1L))
    enc$custom_step_fixed <- rep(as.integer(k == 2L), g * (k - 1L))
    enc$custom_step_B <- kronecker(diag(g), rbind(diag(k - 2L), rep(-1, k - 2L)))
    b <- mfrm_cpp_fast_fit_spec(enc, ctrl)
    expect_flag(a$converged && is.finite(a$loglik))
    if (k == 2L) {
      # The fixed binary threshold is reported as zero SE in the standard
      # parameterization and as unavailable under an explicit fixed map.
      expect_flag(all(a$step_se == 0) && all(is.na(b$step_se)))
      a$step_se <- b$step_se <- NULL
    }
    expect_flag(identical(a, b, num.eq = FALSE, single.NA = FALSE))
  }
})

test_that("coefficient method comparisons retain the individual projections", {
  d <- expand.grid(Person = 1:7, Rater = 1:3, Task = 1:3)
  d$A <- with(d, Person + .2 * Rater + .7 * Task + sin(Person * Rater * Task))
  d$B <- with(d, cos(A * Task) + .2 * Person - .3 * Rater)
  g <- mfrm_g_study(d, c("A", "B"))
  w <- cbind(Both = c(A = .5, B = .5), Diff = c(A = 1, B = -1))
  plan <- mfrm_d_study(g, data.frame(Rater = 2:3, Task = 3:4), w)
  methods <- c("mls", "approximate_f")
  run <- function(p, method) confint(p, method = method, composite = "Diff", assumption = "normal")
  saved <- unserialize(serialize(plan, NULL))
  both <- run(saved, methods)
  parts <- attr(both, "method_results", exact = TRUE)
  expect_identical(names(parts), methods)
  for (m in methods) expect_exact(parts[[m]], run(plan, m))
  expect_identical(saved, plan)
  saved$gstudy$mean_products[[1L]][1L, 1L] <- saved$gstudy$mean_products[[1L]][1L, 1L] + 1
  expect_error(run(saved, methods), "disagree with their ANOVA mean squares")
})

test_that("blocked covariance uses the observed level means in both trace factors", {
  groups <- list(c(2L, 1L, 1L, 2L, 2L, 3L, 3L), c(2L, 2L, 1L, 1L, 1L, 1L, 2L), 7:1)
  variance <- c(.3, .7, .2)
  cells <- lapply(groups, function(x) outer(x, x, "==") * 1)
  V <- Reduce("+", Map("*", cells, variance))
  AV <- lapply(cells, function(z) (z / rowSums(z) - 1 / nrow(z)) %*% V)
  expected <- 2 * vapply(AV, function(a) vapply(AV, function(b) sum(a * t(b)), 0), numeric(3L))
  actual <- .mfrm_gstudy_covariance(groups, variance, diag(3L), block = 3L)
  expect_equal(actual, expected, tolerance = 1e-12)
})

test_that("testlet gradients retain the design of every weighted rating after row permutation", {
  x <- matrix(sin(1:45), 5L)
  g <- matrix(cos(1:35), 5L)
  d <- c(3L, 1L, 5L, 3L, 4L, 1L, 4L, 5L, 5L)
  q <- .testlet_gauss_hermite(7L)
  # Each person uses a different subset. Row 2 is unused and rows recur across blocks.
  evaluate <- function(i) mfrm_cpp_hier_testlet_eval(
    x[i, ], numeric(5), integer(5), matrix(c(-.4, 0, .4), 1L), (1:9) / 20,
    g[i, ], -(1:7) / 15, FALSE, .12, .8, .25, 0, FALSE,
    q$nodes, q$weights, q$nodes, q$weights, 0, 1,
    c(0L, 2L, 4L), 0:4, c(0L, 3L, 4L, 7L, 9L), match(d, i) - 1L,
    c(0L, 1L, 3L, 2L, 2L, 0L, 3L, 1L, 2L), (1:9) / 5, TRUE
  )
  expect_identical(evaluate(1:5), evaluate(c(5L, 3L, 2L, 1L, 4L)))
})

test_that("repeated testlets share likelihoods and scores only for matching rating weights", {
  grid <- expand.grid(Criterion = 1:3, Rater = 1:2, Person = 1:4)
  rules <- lapply(list(q0 = 7L, q1 = 11L, q2 = 3L), .testlet_gauss_hermite)
  for (k in c(1L, 2L, 4L, 8L)) {
    grid$Score <- with(grid, (Criterion + 3L * Rater + 6L * (Person %% 2L)) %% (k + 1L))
    prep <- .testlet_prepare_data(grid, testlet = "Rater", facets = c("Rater", "Criterion"),
                                 rating_min = 0L, rating_max = k)
    # The first and third persons have equal scores but one different weight.
    prep$csr$entry_weight <- rep(c(.5, 1.25, 1), length.out = nrow(grid))
    prep$csr$entry_weight[1L] <- .75
    lay <- .testlet_param_layout(prep)
    par <- sin(seq_len(lay$n_par)) / 5
    par[c(lay$idx_v1, lay$idx_vth)] <- c(.35, .9)
    # Distinct row indices force independent integration of the same ratings.
    single <- prep
    i <- prep$csr$entry_design + 1L
    single$design_X <- prep$design_X[i, , drop = FALSE]
    single$design_offset <- prep$design_offset[i]
    single$design_step_group <- prep$design_step_group[i]
    single$csr$entry_design <- seq_along(i) - 1L
    for (gradient in c(FALSE, TRUE)) {
      expect_exact(.testlet_eval_objective(prep, lay, par, rules, gradient),
                       .testlet_eval_objective(single, lay, par, rules, gradient))
    }
  }
})

test_that("one-level scores agree with a collapsed second level on short and long grids", {
  outer <- .testlet_gauss_hermite(7L)
  for (n in c(7L, 15L, 29L)) {
    q <- .testlet_gauss_hermite(n)
    evaluate <- function(nested) mfrm_cpp_hier_testlet_eval(
      matrix(sin(1:10), 5L), numeric(5), integer(5), matrix(c(-.4, 0, .4), 1L),
      c(-.1, .35), matrix(cos(1:5), 5L), -.2, FALSE, .12, .8, .25, 0, nested,
      outer$nodes, outer$weights, q$nodes, q$weights, 0, 1,
      c(0L, 2L, 4L), 0:4, c(0L, 3L, 4L, 7L, 9L), c(2L, 0L, 4L, 2L, 3L, 0L, 3L, 4L, 4L),
      c(0L, 1L, 3L, 2L, 2L, 0L, 3L, 1L, 2L), (1:9) / 5, TRUE
    )
    one <- evaluate(FALSE)
    two <- evaluate(TRUE)
    # Drop only the right derivative for the added zero variance.
    extra <- length(two$gradient) - 1L
    two$gradient <- two$gradient[-extra]
    two$person_scores <- two$person_scores[, -extra]
    # The two integration paths can round a multiply-add differently.
    # Keep likelihoods and posterior summaries exact. Bound every derivative
    # separately on this small, fixed scale, including each person's score.
    expect_identical(one[1:4], two[1:4])
    expect_identical(dim(one$person_scores), c(2L, length(one$gradient)))
    expect_identical(dim(two$person_scores), dim(one$person_scores))
    for (fit in list(one, two)) {
      expect_identical(fit$gradient, fit$person_scores[1, ] + fit$person_scores[2, ])
    }
    expect_lte(max(abs(one$person_scores - two$person_scores)), 4 * .Machine$double.eps)
    expect_lte(max(abs(one$gradient - two$gradient)), 4 * .Machine$double.eps)
  }
})
