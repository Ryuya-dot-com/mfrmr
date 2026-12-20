test_that("mixed known and free essay locations match an independent ordinal likelihood", {
  scores <- matrix(c(2,2, 0,0, 0,1, 2,1, 0,2, 1,1, 1,2, 2,0, 0,0), ncol = 2, byrow = TRUE)
  d <- data.frame(Essay = rep(letters[1:9], each = 2), Rater = rep(c("A","B"), 9),
                  Score = as.vector(t(scores)))
  anchors <- data.frame(Facet = "Person", Level = letters[1:4], Anchor = c(1.2, -1.4, -.7, .4))
  for (model in c("RSM", "PCM")) {
    fit <- fit_mfrm(d, "Essay", "Rater", "Score", model = model, method = "JML",
                    step_facet = if (model == "PCM") "Rater", anchors = anchors)
    # Free parameters: two rater locations, four interior essay locations and
    # one centered threshold pair per ladder. The last, unanchored essay is extreme.
    nstep <- if (model == "PCM") 2L else 1L
    nll <- function(x) {
      theta <- c(anchors$Anchor, x[3:6])
      step <- rep_len(x[6L + seq_len(nstep)], 2L)
      eta <- outer(theta, x[1:2], "-")
      y <- scores[1:8, ]
      middle <- sweep(eta, 2, step, "-")
      sum(log(1 + exp(middle) + exp(2*eta)) - (y == 1)*middle - (y == 2)*2*eta)
    }
    gradient <- function(x) {
      eta <- outer(c(anchors$Anchor, x[3:6]), x[1:2], "-")
      middle <- exp(sweep(eta, 2, rep_len(x[6L + seq_len(nstep)], 2L), "-"))
      high <- exp(2 * eta)
      den <- 1 + middle + high
      residual <- (middle + 2 * high) / den - scores[1:8, ]
      gstep <- colSums((scores[1:8, ] == 1) - middle / den)
      c(-colSums(residual), rowSums(residual)[5:8], if (nstep == 1L) sum(gstep) else gstep)
    }
    par <- numeric(6L + nstep)
    for (iter in seq_len(15)) {
      info <- stats::optimHess(par, nll, gradient, control = list(ndeps = rep(1e-5, length(par))))
      score <- gradient(par)
      if (max(abs(score)) < 1e-11) break
      par <- par - drop(solve(info, score))
    }
    expect_lt(max(abs(score)), 1e-11)
    V <- solve(info)[1:2, 1:2]
    diff_se <- sqrt(V[1,1] + V[2,2] - 2*V[1,2])
    ct <- mfrm_contrasts(fit, list(B_minus_A = c(A = -1, B = 1)), "Rater")$estimates
    expect_true(fit$readiness$ready)
    expect_equal(fit$n_free_par, length(par))
    expect_equal(as.numeric(logLik(fit)), -nll(par), tolerance = 1e-9)
    expect_equal(fit$facets$Estimate, par[1:2], tolerance = 1e-8)
    expect_equal(fit$person$Estimate[1:8], c(anchors$Anchor, par[3:6]), tolerance = 1e-8)
    expect_equal(unname(vcov(fit, facet = "Rater")), V, tolerance = 1e-8)
    expect_equal(ct$SE, diff_se, tolerance = 1e-8)
    expect_identical(ct$Status, "provided")
    expect_equal(fit$person$ScoreMethod[1:4], rep("fixed_anchor", 4))
    expect_true(all(is.na(fit$person$ModelSE[1:4])))
    expect_equal(fit$person$Estimate[9], -Inf)
    ci <- confint(fit, component = "person")
    expect_equal(unname(attr(ci, "reason_code")[rownames(ci)[1:4]]), rep("fixed_by_design", 4))
    persons <- tidy(fit, component = "persons")
    expect_identical(persons$inference_status[1:4], rep("fixed_by_design", 4))
    expect_identical(persons$inference_reason[1:4], rep("fixed_by_design", 4))
    expect_equal(persons$estimate[1:4], anchors$Anchor)
    expect_true(all(is.na(persons[1:4, c("std.error", "conf.low", "conf.high")])))
    expect_identical(persons$inference_reason[9], "extreme_person_score")
    expect_equal(fit$person$ObsCount[1:4], rep(2,4))
    path <- tempfile()
    saveRDS(fit, path)
    restored <- readRDS(path)
    expect_identical(mfrm_contrasts(restored, list(B_minus_A = c(A = -1, B = 1)), "Rater")$estimates, ct)
  }
})

test_that("external benchmarks link disjoint panels and one-sided evidence is withheld", {
  d <- data.frame(Essay = letters[1:8], Rater = rep(c("A", "B"), each = 4),
                  Score = c(0,0,0,1, 0,0,1,1))
  a <- data.frame(Facet = "Essay", Level = d$Essay, Anchor = 0)
  run <- function(d, a) fit_mfrm(d, "Essay", "Rater", "Score", method = "JML",
                                  anchors = a, warn_connectivity = FALSE)
  contrast <- function(fit) mfrm_contrasts(fit, list(B_minus_A = c(A = -1, B = 1)), "Rater")$estimates
  fit <- run(d, a)
  ct <- contrast(fit)
  expect_false(fit$connectivity$connected)
  expect_equal(ct$SharedPersons, 0L)
  expect_identical(ct$LinkBasis, "conditional on fixed abilities")
  expect_equal(ct$Estimate, -log(3), tolerance = 1e-8)
  expect_equal(ct$SE, sqrt(1/(4*.25*.75) + 1/(4*.5*.5)), tolerance = 1e-7)
  sensitivity <- mfrm_anchor_sensitivity(fit, list(B_minus_A = c(A = -1, B = 1)))
  separated <- which(sensitivity$ReleasedID == "d")
  expect_identical(sensitivity$Status[separated], "no_finite_contrast_mle")
  expect_true(is.na(sensitivity$Change[separated]))
  expect_equal(sensitivity$Estimate[which(sensitivity$ReleasedID == "a")], -log(2), tolerance = 1e-8)
  expect_equal(sum(sensitivity$Status == "provided"), 8)
  shift <- run(d[8:1, ], transform(a, Anchor = Anchor + 1.5))
  expect_equal(shift$facets$Estimate, fit$facets$Estimate + 1.5, tolerance = 1e-8)
  expect_equal(contrast(shift)$SE, ct$SE, tolerance = 1e-8)
  sep <- suppressWarnings(run(transform(d, Score = ifelse(Rater == "B", 1, Score)), a))
  expect_identical(contrast(sep)$Status, "no_finite_contrast_mle")
  expect_true(is.na(contrast(sep)$Estimate))
  no_link <- run(d, a[1:4, ])
  expect_identical(contrast(no_link)$Status, "unidentified_contrast")
  third <- data.frame(Essay = letters[9:12], Rater = "C", Score = c(0,1,1,0))
  partial <- run(rbind(d, third), a)
  local <- mfrm_contrasts(partial, list(B_A = c(A = -1, B = 1), C_A = c(A = -1, C = 1)), "Rater")$estimates
  expect_equal(local$Status, c("provided", "unidentified_contrast"))
  expect_equal(local$Estimate[1], ct$Estimate, tolerance = 1e-8)
  result <- mfrm_contrasts(partial, list(B_A = c(A = -1, B = 1), C_A = c(A = -1, C = 1)), "Rater", level = .9)
  expect_equal(summary(result), result$estimates)
  expect_identical(names(coef(result)), c("B_A", "C_A"))
  expect_equal(unname(coef(result)), result$estimates$Estimate)
  expect_identical(vcov(result), result$covariance)
  expect_warning(output <- capture.output(print(result)), class = "mfrm_nonunique_contrast_warning")
  expect_true(any(grepl("unidentified_contrast", output)))
  expect_true(any(grepl("NonuniqueValue", output)))
  bounds <- confint(result)
  expect_equal(unname(bounds[, 1]), result$estimates$Lower)
  expect_identical(attr(bounds, "reason_code"), c(C_A = "unidentified_contrast"))
  expect_equal(unname(confint(result, "B_A", level = .8)[1, ]),
               ct$Estimate + c(-1, 1) * qnorm(.9) * ct$SE)
  expect_equal(confint(result, 2L), confint(result, "C_A"))
  expect_error(confint(result, "missing"), "Select contrasts")
  expect_error(confint(result, 1.5), "Select contrasts")
  expect_error(confint(result, level = 1), "level")
  expect_error(coef(partial, facet_contrasts = list()), "empty")
  expect_error(vcov(partial, facet_contrasts = list()), "empty")
  pp <- tidy(partial, component = "persons")
  expect_true(all(grepl("fixed_by_design", pp$inference_reason[pp$term %in% a$Level])))
  expect_equal(local$SE[1], ct$SE, tolerance = 1e-7)
})

test_that("person anchors survive export, batch calibration and baseline matching", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  base <- fit_mfrm(d, "Person", facets, "Score", method = "JML")
  a <- make_anchor_table(base, facets = character(), include_person = TRUE)
  expect_equal(a$Level, base$person$Person)
  a <- head(a, 3)
  fit <- fit_mfrm(d, "Person", facets, "Score", method = "JML", anchors = a)
  wf <- step_mfrm_measure(mfrm_workflow(d, "Person", facets, "Score"), method = "JML",
                          anchors = a, xtreme = 0)
  expect_equal(wf$fit$facets$Estimate, fit$facets$Estimate)
  expect_equal(.mfrm_displacement_report(fit)$Type, rep("Fixed ability", nrow(a)))
  tab <- .mfrm_table7_elements(fit, c("Estimate","ModelSE","RealSE","FairM","FairZ"))
  expect_identical(tab$InferenceReason[match(a$Level, tab$Level)], rep("fixed_by_design", nrow(a)))
  exported <- make_anchor_table(fit, facets = character(), include_person = TRUE)
  fixed <- exported[match(a$Level, exported$Level), ]
  expect_equal(fixed$Anchor, a$Anchor, tolerance = 1e-12)
  expect_identical(fixed$Facet, a$Facet)
  bat <- mfrm_batch_fit(d, "Person", facets, "Score", method = "JML", anchors = a,
                        score_matrix = cbind(d$Score,d$Score), return_fits = TRUE)
  expect_equal(bat[[2]]$person, fit$person)
  only <- anchor_to_baseline(d, base, "Person", facets, "Score", method = "JML",
                             anchor_facets = character(), include_person = TRUE)
  expect_equal(only$fit$person$Estimate, base$person$Estimate)
  expect_equal(only$fit$facets$Estimate, base$facets$Estimate, tolerance = 1e-7)
  for (method in c("CML", "MML", "JML_jeffreys"))
    expect_error(fit_mfrm(d, "Person", facets, "Score", method = method, anchors = a), "ordinary RSM/PCM JML")
  expect_error(fit_mfrm(d, "Person", facets, "Score", model = "GMFRM", step_facet = "Criterion",
                        slope_facet = "Rater", method = "JML", anchors = a), "ordinary RSM/PCM JML")
  expect_error(fit_mfrm(d, "Person", facets, "Score", method = "JML", anchors = transform(a, Level="absent", Anchor=1)), "Unmatched anchor")
  expect_error(fit_mfrm(d, "Person", facets, "Score", method = "JML", anchors = rbind(a,transform(a,Anchor=Anchor+1))), "Conflicting duplicate")
})

test_that("benchmark sensitivity reproduces explicit refits on the same ratings", {
  d <- load_mfrmr_data("example_core")
  d$Essay <- as.character(d$Person)
  d$Person <- as.character(d$Rater)
  # The first essay and a rater share an ID; only the essay may be released.
  d$Essay[d$Essay == "P001"] <- "R01"
  a <- data.frame(Facet = c("Essay", "Essay", "Person"), Level = c("R01", "P002", "R01"),
                  Anchor = c(-1, 1, 0.4))
  weights <- list(forward = c(R01 = -1, R02 = 1), reverse = c(R01 = 1, R02 = -1))
  for (model in c("RSM", "PCM")) {
    fit <- function(anchors) fit_mfrm(d, "Essay", c("Person", "Criterion"), "Score",
      model = model, method = "JML", step_facet = if (model == "PCM") "Criterion",
      anchors = anchors, xtreme = 0.3)
    original <- fit(a)
    path <- tempfile()
    saveRDS(original, path)
    x <- mfrm_anchor_sensitivity(readRDS(path), weights, "Person", level = 0.90)
    expect_equal(nrow(x), 6L)
    expect_equal(x$RemainingAnchors, rep(c(2L, 1L, 1L), each = 2))
    expect_true(all(x$RetainedRows == nrow(d)))
    baseline <- x[is.na(x$ReleasedID), ]
    expect_equal(baseline$Change, c(0, 0))
    cols <- c("Contrast", "Status", "Estimate", "SE", "Lower", "Upper")
    for (i in 1:2) {
      ref <- mfrm_contrasts(fit(a[-i, ]), weights, "Person", level = 0.90)$estimates
      row <- which(x$ReleasedID == a$Level[i])
      expect_equal(as.list(x[row, cols]), as.list(ref[cols]), tolerance = 1e-8)
      expect_equal(x$Change[row], ref$Estimate - baseline$Estimate, tolerance = 1e-8)
      expect_equal(x$AnchorTheta[row], rep(a$Anchor[i], 2))
    }
  }
})

test_that("benchmark sensitivity distinguishes loss of a link from loss of the origin", {
  d <- data.frame(Essay = rep(c("a", "b", "c"), each = 2),
                  Rater = rep(c("A", "A", "B"), each = 2), Score = rep(0:1, 3))
  a <- data.frame(Facet = "Essay", Level = c("a", "b", "c"), Anchor = c(0, 0, 0))
  w <- list(B_A = c(A = -1, B = 1))
  f <- fit_mfrm(d, "Essay", "Rater", "Score", method = "JML", anchors = a,
                repeated_ratings = "independent", warn_connectivity = FALSE)
  x <- mfrm_anchor_sensitivity(f, w)
  expect_identical(x$Status, c(rep("provided", 3), "unidentified_contrast"))
  expect_true(all(is.na(x[4, c("Estimate", "Change", "SE", "Lower", "Upper")])))
  expect_equal(x$SE[1], sqrt(3))
  expect_equal(x$SE[2:3], c(2, 2))

  d <- load_mfrmr_data("example_core")
  run <- function(a) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML", anchors = a)
  a <- data.frame(Facet = "Person", Level = "P001", Anchor = 1)
  w <- list(B_A = c(R01 = -1, R02 = 1))
  ordinary <- run(NULL)
  x <- mfrm_anchor_sensitivity(run(a), w)
  expect_equal(x$RemainingAnchors, 1:0)
  ref <- mfrm_contrasts(ordinary, w, "Rater")$estimates
  expect_identical(x$Status[2], "provided")
  expect_equal(x$Estimate[2], ref$Estimate, tolerance = 1e-7)
  expect_equal(x$SE[2], ref$SE, tolerance = 1e-7)
  expect_error(mfrm_anchor_sensitivity(ordinary, w), "no fixed person")
})
