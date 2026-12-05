# Synthetic one-shared-essay study, S1_bridge1_rsm. The three score columns
# preserve the original row order and share the same 496-row assignment.
essay_ratings <- function(rep = "r001") {
  x <- readRDS(test_path("fixtures", "jml-one-shared-essay.rds"))
  data.frame(x[1:3], Score = x[[rep]])
}

panel_jml <- function(d, model = "RSM", ...) {
  suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    method = "JML", model = model, step_facet = if (model == "PCM") "Criterion",
    category_policy = "preserve", rating_min = 1, rating_max = 5, ...))
}

panel_w <- setNames(rep(c(-1, 1), each = 3) / 3, paste0("R", 1:6))
panel_result <- function(f, w = list(D = panel_w)) mfrm_contrasts(f, w, "Rater", response_id = "Person")

test_that("the same one-essay assignment supports a finite interval or a separated contrast", {
  for (rep in c("r001", "r106", "r171")) {
    f <- panel_jml(essay_ratings(rep))
    out <- panel_result(f, list(D = panel_w, reversed = -panel_w))
    z <- out$estimates
    expect_equal(z$SharedResponses, c(1L, 1L))
    shared <- subset(out$overlap, Contrast == "D")
    expect_equal(shared$Person, rep("P30", 2))
    expect_equal(shared$Ratings, c(12L, 12L))
    expect_equal(shared$ScoreTotal, switch(rep, r001 = c(58,59), r106 = c(60,54), r171 = c(60,56)))
    if (rep == "r001") {
      expect_true(summary(f)$readiness$ready)
      expect_equal(z$Status, rep("provided", 2))
      expect_equal(z$Estimate, c(-.7108453, .7108453), tolerance = 1e-6)
      expect_equal(z$SE, rep(1.255601, 2), tolerance = 1e-6)
      expect_equal(z$Lower[1], -z$Upper[2])
      expect_equal(out$covariance, out$weights %*% vcov(f, facet = "Rater") %*% t(out$weights))
    } else {
      expect_false(summary(f)$readiness$ready)
      expect_equal(z$Status, rep("no_finite_contrast_mle", 2))
      expect_true(all(is.na(z[c("Estimate", "SE", "Lower", "Upper")])))
      expect_true(all(is.na(out$covariance)))
      expect_error(confint(f), "structural_likelihood_boundary")
      expect_error(vcov(f, facet = "Rater"), "mfrm_contrasts")
      f$boundary_audit <- list(status = "not_detected_sufficient_test", audit_version = 2L)
      f$readiness <- list(status = "ready", ready = TRUE)
      saved <- unserialize(serialize(f, NULL))
      expect_false(summary(saved)$readiness$ready)
      expect_equal(panel_result(saved)$estimates$Status, "no_finite_contrast_mle")
      saved$encoding$score0 <- NULL
      expect_match(panel_result(saved)$estimates$Status, "boundary_check_unavailable")
    }
  }
})

test_that("counter-evidence, rubric steps, anchor constraints and sign determine estimability", {
  d <- essay_ratings("r106")
  a <- which(d$Person == "P30" & d$Rater %in% names(panel_w)[panel_w < 0])
  for (model in c("RSM", "PCM")) {
    reverse <- d[rev(seq_len(nrow(d))), ]
    reverse$Score <- 6L - reverse$Score
    expect_equal(panel_result(panel_jml(reverse, model))$estimates$Status, "no_finite_contrast_mle")
    counter <- d
    counter$Score[a[1]] <- 4L
    expect_equal(panel_result(panel_jml(counter, model))$estimates$Status, "provided")
    anchors <- data.frame(Facet = "Rater", Level = c("R1","R4"), Anchor = c(-.1,.1))
    expect_equal(panel_result(panel_jml(d, model, anchors = anchors[1L, ]))$estimates$Status, "no_finite_contrast_mle")
    fixed <- panel_result(panel_jml(d, model, anchors = anchors), list(D = panel_w, fixed = c(R4 = 1, R1 = -1)))
    expect_equal(fixed$estimates$Status, c("provided", "fixed_by_design"))
    expect_equal(fixed$estimates$Estimate[2], .2)
    expect_equal(unname(fixed$covariance[2, ]), c(0,0))
  }
  d$Score[d$Criterion == "C2" & d$Score == 3L] <- 2L
  empty <- panel_jml(d, "PCM")
  expect_true("unobserved_step_category" %in% summary(empty)$readiness$reason_codes)
  expect_false(panel_result(empty)$estimates$Status == "provided")
})

test_that("a flat component origin permits identified contrasts with all-data profiled covariance", {
  d <- essay_ratings()
  d <- subset(d, !(Person == "P30" & Rater %in% c("R4","R5","R6")))
  within <- c(R3 = 1, R1 = -.5, R2 = -.5)
  for (model in c("RSM", "PCM")) {
    f <- panel_jml(d, model)
    r <- panel_result(f, list(within = within, between = panel_w))
    expect_equal(r$estimates$Status, c("provided", "unidentified_contrast"))
    expect_true(is.na(r$covariance[1,2]))
    expect_equal(r$estimates$SharedPersons[2], 0)
    expect_match(r$design$CovarianceBasis, "identified subspace")
    # Choose one arbitrary origin in each disconnected panel. This independent
    # refit keeps the same ratings and common/criterion-specific threshold model.
    anchors <- data.frame(Facet = "Rater", Level = c("R1", "R4"), Anchor = c(1, -.5))
    anchored <- panel_jml(d, model, anchors = anchors)
    a <- panel_result(anchored, list(within = within))$estimates
    expect_equal(r$estimates$Estimate[1], a$Estimate, tolerance = 1e-6)
    expect_equal(r$estimates$SE[1], a$SE, tolerance = 1e-6)
  }
})

test_that("batch and workflow reports use each response vector and the performance identifier", {
  d <- essay_ratings()
  d$Task <- ifelse(d$Rater %in% c("R1","R2","R3"), "first", "second")
  b <- suppressWarnings(mfrm_batch_fit(d, "Person", c("Rater","Criterion"), "Score",
    score_matrix = cbind(d$Score, essay_ratings("r106")$Score, essay_ratings("r171")$Score),
    model = "RSM", method = "JML", rating_min = 1L, rating_max = 5L))
  expect_equal(vapply(b, function(f) panel_result(f)$estimates$Status, ""), c("provided", rep("no_finite_contrast_mle",2)), ignore_attr = TRUE)
  by_task <- mfrm_contrasts(b[[1]], list(D = panel_w), "Rater", response_id = "Task")$estimates
  expect_equal(by_task$SharedPersons, 1)
  expect_equal(by_task$SharedResponses, 0)
  expect_true(is.na(mfrm_contrasts(b[[1]], list(D = panel_w), "Rater")$estimates$SharedResponses))
  d$Score <- essay_ratings("r106")$Score
  wf <- mfrm_workflow(d, "Person", c("Rater","Criterion"), "Score", fit = b[[2]])
  direct <- panel_result(b[[2]])$estimates
  expect_equal(summary(b[[2]], facet_contrasts = list(D = panel_w), response_id = "Person")$contrasts$estimates, direct)
  expect_equal(summary(wf, facet_contrasts = list(D = panel_w), response_id = "Person")$report_tables[["Main facet contrasts"]], direct)
  md <- render_mfrm_report(wf, facet_contrasts = list(D = panel_w), response_id = "Person", include_rater_cards = FALSE)
  expect_match(md, "no_finite_contrast_mle")
  expect_match(md, "Direct overlap")
  expect_match(md, "P30")
})

test_that("multiple separating rays and finite indirect links are distinguished", {
  d <- data.frame(Person = rep(c("a1","a2","b1","b2"), each = 2),
                  Rater = c("R1","R2","R1","R2","R1","R3","R1","R3"), Score = rep(c(1,0),4))
  fit <- function(d) suppressWarnings(fit_mfrm(d, "Person", "Rater", "Score", method = "JML", model = "RSM"))
  # Both R2 and R3 can move away from R1 independently.
  z <- mfrm_contrasts(fit(d), list(diff = c(R2=1,R3=-1), reverse = c(R2=-1,R3=1)), "Rater")
  expect_equal(z$estimates$Status, rep("no_finite_contrast_mle", 2))
  d$Rater <- c("R1","R2","R1","R2","R2","R3","R2","R3")
  d$Score <- c(1,0,0,1,1,0,0,1)
  r <- mfrm_contrasts(fit(d), list(endpoints = c(R1=-1,R3=1)), "Rater")$estimates
  expect_equal(r$Status, "provided")
  expect_equal(r$SharedPersons, 0L)
  expect_equal(r$LinkBasis, "indirect rating design")
  expect_equal(r$SE, sqrt(8))
})
