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
    expect_identical(s$Decision,"hold")
    expect_identical(s$Status,"local_dependence")
    expect_true(is.na(s$SE) && is.na(s$Lower) && is.na(s$Upper))
    expect_true(all(is.na(confint(f,se_type=type))))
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
    expect_identical(batch$probs, do.call(rbind, lapply(single, `[[`, "probs")))
    for (name in c("expected", "variance"))
      expect_identical(batch[[name]], vapply(single, `[[`, 0, name))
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
    expect_identical(fit$has_replicates, repeated)
    expect_identical(summary(unserialize(serialize(fit, NULL))), summary(fit))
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
