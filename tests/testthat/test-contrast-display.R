display_w <- list(D = setNames(rep(c(-1, 1) / 3, each = 3), c("A1","A2","A3","B1","B2","B3")),
                  A21 = c(A2 = 1, A1 = -1), B21 = c(B2 = 1, B1 = -1))
display_data <- readRDS(test_path("fixtures", "split-43130001.rds"))
display_fit <- function(method = "CML", anchors = NULL) {
  suppressWarnings(fit_mfrm(display_data, "Person", c("Rater", "Criterion"), "Score",
    method = method, rating_min = 1, rating_max = 5, anchors = anchors))
}

panel_ratings <- function(split = 24, bridges = 0) {
  d <- load_mfrmr_data("example_core")
  id <- as.integer(factor(d$Person))
  d[(id <= split) == (d$Rater %in% c("R01", "R02")) | id <= bridges, ]
}
panel_weights <- list(Gap = c(R01 = -.5, R02 = -.5, R03 = .5, R04 = .5),
                      A21 = c(R01 = -1, R02 = 1), B21 = c(R03 = -1, R04 = 1),
                      Both = c(R01 = -1, R02 = 1, R03 = -1, R04 = 1))
panel_mml <- function(d, ...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                      method = "MML", warn_connectivity = FALSE, ...)

test_that("MML separates population-only and within-panel comparisons even at unequal sizes", {
  for (n in c(12, 24, 36)) {
    d <- panel_ratings(n)
    fit <- panel_mml(d)
    expect_identical(fit$readiness$reason_codes, "population_assumption_linked")
    expect_error(confint(fit), "population_assumption_linked")
    expect_warning(coef(fit, "facets"), class = "mfrm_population_link_warning")
    expect_warning(vcov(fit, facet = "Rater"), class = "mfrm_population_link_warning")
    x <- mfrm_contrasts(fit, panel_weights, "Rater", tolerance = .30)
    tab <- summary(x)
    # Independent estimability check with one unrestricted column per
    # person, rater and criterion, without the package's parameter maps.
    X <- cbind(model.matrix(~ 0 + Person, d), model.matrix(~ 0 + Rater, d),
               model.matrix(~ 0 + Criterion, d))
    targets <- matrix(0, nrow(x$weights), ncol(X))
    targets[, match(paste0("Rater", colnames(x$weights)), colnames(X))] <- x$weights
    supported <- apply(targets, 1, function(t) qr(rbind(X, t))$rank == qr(X)$rank)
    expect_identical(tab$WithinPersonSupport, supported)
    expect_identical(supported, c(FALSE, TRUE, TRUE, TRUE))
    expect_identical(tab$Status, c("inference_not_ready/population_assumption_linked", rep("provided", 3)))
    expect_identical(tab$Interpretation[1], "Population link required")
    expect_true(all(is.na(c(coef(x)[1], vcov(x)[1, ], confint(x)[1, ]))))
    expect_identical(tab$Decision[1], "hold")
    expect_equal(tab$Estimate[4], sum(tab$Estimate[2:3]))
    expect_equal(tab$SE[4]^2, sum(vcov(x)[2:3, 2:3]))
    # The full inverse information includes the estimated mean and SD.
    T <- x$weights[-1, ] %*% rbind(diag(3), -1)
    expect_equal(vcov(x)[-1, -1], T %*% fit$xi_covariance_model[1:3, 1:3] %*% t(T))
    sw <- mfrm_contrasts(fit, panel_weights, "Rater", se_type = "sandwich")
    expect_equal(vcov(sw)[-1, -1], T %*% fit$xi_covariance_sandwich[1:3, 1:3] %*% t(T))
    expect_match(summary(sw)$NextCheck[2], "few independent persons")
  }
  old <- fit
  old$conditional_location_rank <- list(rank = 6L, columns = 6L)
  old$readiness <- list(ready = TRUE, status = "ready", reason_codes = character())
  expect_false(summary(old)$readiness$ready)
  expect_identical(summary(mfrm_contrasts(old, panel_weights, "Rater"))$Status, tab$Status)
  saved <- x
  saved$estimates$WithinPersonSupport <- NULL
  for (extract in list(summary, coef, vcov, confint))
    expect_warning(extract(saved), class = "mfrm_population_link_warning")
  old$converged <- FALSE
  bad <- mfrm_contrasts(old, panel_weights, "Rater")
  expect_true(all(is.na(coef(bad))))
  expect_true(all(grepl("optimizer_not_converged", summary(bad)$Status)))
})

test_that("MML support follows constraints and indirect comparisons, not direct overlap counts", {
  d <- panel_ratings()
  anchors <- data.frame(Facet = "Rater", Level = c("R01", "R03"), Anchor = c(-.2, .2))
  w <- c(panel_weights[1], list(Fixed = c(R03 = 1, R01 = -1)))
  x <- mfrm_contrasts(panel_mml(d, anchors = anchors), w, "Rater")
  expect_identical(x$estimates$Status, c("provided", "fixed_by_design"))
  expect_identical(x$estimates$WithinPersonSupport, c(TRUE, NA))
  expect_equal(x$estimates$SharedPersons, c(0, 0))
  expect_match(x$estimates$NextCheck[1], "anchor uncertainty.*indirect links")
  partial <- panel_mml(d, anchors = anchors[1, ], model = "PCM", step_facet = "Criterion")
  tab <- summary(mfrm_contrasts(partial, panel_weights, "Rater"))
  expect_false(tab$WithinPersonSupport[1])
  expect_true(all(tab$Status[-1] == "provided"))
  # A genuinely free facet origin may shift without changing any contrast.
  free <- panel_mml(panel_ratings(bridges = 48), noncenter_facet = "Rater")
  expect_true(free$readiness$ready)
  expect_true(all(mfrm_contrasts(free, w, "Rater")$estimates$WithinPersonSupport))
  fixed_sd <- suppressWarnings(panel_mml(panel_ratings(bridges = 48), noncenter_facet = "Rater",
                                         population_sd = 1))
  sensitivity <- mfrm_contrasts(free, w, "Rater", population_alternative = fixed_sd)
  expect_match(sensitivity$design$AlternativePopulation, "SD fixed at 1")
  expect_true(all(is.finite(sensitivity$population_sensitivity$Change)))
})

test_that("population sensitivity keeps the same ratings and reports a reversal with two links", {
  d <- panel_ratings(bridges = 2)
  f <- panel_mml(d)
  g <- panel_mml(d, population_formula = ~ Group, person_data = unique(d[c("Person", "Group")]))
  expect_true(f$readiness$ready && g$readiness$ready)
  cmp <- mfrm_contrasts(f, panel_weights, "Rater", population_alternative = g)
  tab <- summary(cmp)
  expect_equal(tab$SharedPersons[1:3], c(2, 24, 26))
  expect_equal(tab$ComparedPersons[1:3], c(48, 24, 26))
  expect_true(all(tab$WithinPersonSupport))
  expect_match(tab$NextCheck[1], "partial")
  expect_match(tab$NextCheck[2], "full person overlap")
  sens <- summary(cmp, type = "population")
  expect_identical(sens$SignReversed, c(TRUE, FALSE, FALSE, FALSE))
  expect_equal(sens$Change, unname(coef(mfrm_contrasts(g, panel_weights, "Rater")) - coef(cmp)))
  expect_true(sens$Lower[1] > 0 && sens$AlternativeLower[1] < 0 && sens$AlternativeUpper[1] > 0)
  expect_identical(summary(unserialize(serialize(cmp, NULL)), type = "population"), sens)
  expect_output(print(cmp), "Population sensitivity")
  expect_error(mfrm_contrasts(f, panel_weights, "Rater", population_alternative = f), "different population")
  changed <- g
  changed$encoding$score0[1] <- changed$encoding$score0[1] + 1L
  expect_error(mfrm_contrasts(f, panel_weights, "Rater", population_alternative = changed), "same ratings")
  changed <- g
  changed$encoding$facet_signs[1] <- 1L
  expect_error(mfrm_contrasts(f, panel_weights, "Rater", population_alternative = changed), "constraints")
  g$converged <- FALSE
  held <- mfrm_contrasts(f, panel_weights, "Rater", population_alternative = g)
  expect_true(all(is.na(held$population_sensitivity$SignReversed)))
  expect_true(all(is.na(held$population_sensitivity$Change)))
})

test_that("workflow and assessment report show the MML comparison on the same scale", {
  skip_on_cran()
  d <- panel_ratings(bridges = 2)
  f <- panel_mml(d)
  g <- panel_mml(d, population_formula = ~ Group, person_data = unique(d[c("Person", "Group")]))
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = f)
  s <- summary(wf, facet_contrasts = panel_weights, population_alternative = g)
  expect_true(s$report_tables[["Population sensitivity"]]$SignReversed[1])
  md <- render_mfrm_report(wf, facet_contrasts = panel_weights, population_alternative = g,
                           include_rater_cards = FALSE)
  expect_match(md, "reversed 1 of 4")
  expect_match(md, "GroupB")
  expect_match(md, "SharedPersons | ComparedPersons", fixed = TRUE)
  expect_match(md, "WithinPersonSupport")
  expect_match(md, "Population sensitivity")
})

test_that("the contrast display separates three holds in the same conditional fit", {
  f <- display_fit()
  r <- mfrm_contrasts(f, display_w, "Rater", tolerance = .30)
  tab <- summary(r)
  expect_identical(tab$Decision, rep("hold", 3))
  expect_identical(tab$Interpretation, c("Not identified","Spans both limits","Includes upper limit"))
  expect_identical(tab$DecisionReason, c("unidentified_contrast", rep("overlaps_tolerance_boundary", 2)))
  expect_true(is.na(tab$Estimate[1]) && all(is.finite(tab$Estimate[2:3])))
  expect_match(tab$NextCheck[1], "shared criteria")
  expect_match(tab$NextCheck[1], "response IDs")
  expect_match(tab$NextCheck[2], "additional ratings")
  expect_match(tab$NextCheck[3], "upper tolerance limit")
  identified <- mfrm_contrasts(f, display_w, "Rater", tolerance = .30, response_id = "Person")
  expect_false(any(grepl("unverified", identified$estimates$NextCheck)))
  expect_identical(identified$estimates$SharedResponses[1], 60L)
  expect_match(identified$estimates$NextCheck[1], "response IDs distinguish versions")
  expect_false(any(grepl("Equal overlap counts", tab$NextCheck)))
  expect_identical(identified$estimates$Interpretation, tab$Interpretation)
  withr::local_options(width = 80)
  lines <- capture.output(print(r))
  expect_match(lines[1], "D is not identified. A21 and B21 are inconclusive", fixed=TRUE)
  expect_true(any(grepl("cannot establish an ordering or a tie", lines, fixed = TRUE)))
  expect_true(any(grepl("A21 = A2 - A1", lines, fixed = TRUE)))
  expect_true(any(grepl("D = mean(B1, B2, B3) - mean(A1, A2, A3)", lines, fixed = TRUE)))
  expect_equal(sum(grepl("Check task and response IDs", lines)), 1)
  expect_false(any(grepl("unidentified_contrast", lines)))
  expect_output(print(r, details=TRUE), "unidentified_contrast")
  expect_true(any(grepl("D +hold +Not identified", lines)))
  expect_true(any(grepl("A21 +hold +Spans both limits", lines)))
  expect_true(any(grepl("B21 +hold +Includes upper limit", lines)))
  expect_false(any(grepl("NonuniqueValue", lines)))
  expect_true(any(grepl("CML.*Rater.*95%", lines)))
  expect_true(any(grepl("unrounded", lines)))
  sm <- summary(f, facet_contrasts = display_w, contrast_facet = "Rater", tolerance = .30)
  expect_output(print(sm), "B21 +hold +Includes upper limit")
  txt <- capture.output(print(sm))
  expect_true(grep("D is not identified", txt) < grep("Inference:", txt))
  old <- unserialize(serialize(r, NULL))
  old$estimates[c("Interpretation","NextCheck")] <- NULL
  expect_identical(summary(old), tab)
  expect_identical(summary(old, tolerance = .15), summary(r, tolerance = .15))
  expect_identical(summary(old, tolerance = .15)$Decision, c("hold","hold","review"))
  expect_identical(summary(old, tolerance = 3)$Decision, c("hold","equivalent","equivalent"))
  expect_identical(.mfrm_contrast_tables(old)[["Main facet contrasts"]], tab)
  expect_identical(capture.output(print(old)), lines)
  expect_identical(coef(old), coef(r))
  expect_identical(confint(old), confint(r))
  expect_identical(vcov(old), vcov(r))
  expect_identical(summary(r), tab)
})

test_that("one-sided overlaps include exact outer contact and are distinct from unavailable limits", {
  d <- data.frame(Status = c(rep("provided", 8), "fixed_by_design", "no_finite_contrast_mle",
    "contrast_invariant_covariance_unverified", "scale_weakly_identified",
    "inference_not_ready/structural_likelihood_boundary", "unidentified_contrast"),
    Lower = c(-.2, .4, .4+1e-12, -.3, -.3, -.3, -.3, NA, rep(-.1,6)),
    Upper = c(.4, .41, .41, -.2, -.2-1e-12, .41, .4, .3, rep(.1,6)))
  z <- .mfrm_contrast_output(d, c(-.2, .4))
  expect_identical(z$Interpretation, c("Within tolerance","Includes upper limit","Above tolerance",
    "Includes lower limit","Below tolerance","Spans both limits","Includes lower limit",
    "Invalid interval","Fixed by design","No finite estimate","Covariance unverified",
    "Weak scale","Fit at boundary","Not identified"))
  expect_identical(z$Decision[8:14], rep("hold", 7))
  expect_true(all(nzchar(z$NextCheck[z$Decision=="hold"])))
  rev <- .mfrm_contrast_output(transform(d, Lower=-Upper, Upper=-Lower), c(-.4,.2))
  expect_identical(rev$Decision, z$Decision)
  expect_identical(rev$Interpretation[2:5], z$Interpretation[c(4,5,2,3)])
  without <- .mfrm_contrast_output(d)
  expect_false("Decision" %in% names(without))
  expect_true(all(without$Interpretation[1:7] == "Interval available"))
  expect_identical(.mfrm_contrast_output(z, .4), .mfrm_contrast_output(d, .4))
  expect_identical(.mfrm_contrast_output(transform(d, Provided=FALSE), .3)$Interpretation[1],
                   "Interval unavailable")
})

test_that("the context includes anchors on other facets, fixed values and population assumptions", {
  a <- data.frame(Facet="Criterion", Level=c("C1","C3"), Anchor=c(-.45,.15))
  anchored <- mfrm_contrasts(display_fit(anchors=a), display_w, "Rater", tolerance=.3)
  expect_true(all(anchored$estimates$LinkBasis=="conditional on calibration anchors"))
  expect_true(all(grepl("anchor uncertainty", anchored$estimates$NextCheck)))
  shared <- mfrm_contrasts(display_fit(anchors=a), display_w, "Rater",
                           tolerance=.3, response_id="Person")
  expect_equal(sum(grepl("Verify anchor sources", capture.output(print(shared)))), 1)
  old <- anchored
  old$estimates[c("Interpretation","NextCheck")] <- NULL
  old$estimates$LinkBasis <- "shared persons"
  expect_identical(summary(old), anchored$estimates)
  fixed <- data.frame(Facet="Rater", Level=c("A1","A2"), Anchor=c(-.2,0))
  fixed <- mfrm_contrasts(display_fit(anchors=fixed), display_w, "Rater", tolerance=.3)
  expect_identical(fixed$estimates$Interpretation[1:2], c("Not identified","Fixed by design"))
  expect_match(fixed$estimates$NextCheck[2], "imposed")
  expect_true(is.na(fixed$estimates$SE[2]) && is.finite(fixed$estimates$Estimate[2]))
  ctx <- data.frame(Status="provided", Lower=-1, Upper=1, SharedPersons=3L,
    SharedResponses=c(0L, NA_integer_), LinkBasis=c("conditional on fixed abilities",
                                                  "population model and observed rating design"))
  out <- .mfrm_contrast_output(ctx, .3)
  expect_match(out$NextCheck[1], "anchor sources.*no shared performances")
  expect_match(out$NextCheck[2], "population assumptions.*unverified")
})

test_that("arbitrary JML coordinates are isolated from estimates and decisions in printed summaries", {
  f <- display_fit("JML")
  s <- summary(f, facet_contrasts=display_w, contrast_facet="Rater", tolerance=.30)
  r <- s$contrasts
  expect_warning(lines <- capture.output(print(s)), class="mfrm_nonunique_contrast_warning")
  expect_equal(length(grep("NonuniqueValue", lines)),1L)
  expect_true(which(grepl("Diagnostic only", lines)) < which(grepl("NonuniqueValue", lines)))
  expect_true(any(grepl("D +hold +Not identified +NA +NA +NA +NA", lines)))
  expect_true(is.finite(r$estimates$NonuniqueValue[1L]))
  expect_warning(detail <- capture.output(print(r, details=TRUE)), class="mfrm_nonunique_contrast_warning")
  expect_true(any(grepl("NonuniqueValue is hidden", lines)))
  expect_false(any(grepl("NonuniqueValue is hidden", detail)))
  expected_row <- capture.output(print(
    r$estimates[1L, c("Contrast", "NonuniqueValue"), drop = FALSE],
    row.names = FALSE, digits = 4L
  ))[2L]
  expect_true(expected_row %in% detail)
  altered <- r
  altered$estimates$NonuniqueValue[1L] <- -1e6
  expect_identical(coef(r), coef(altered))
  expect_identical(vcov(r), vcov(altered))
  expect_identical(confint(r), confint(altered))
  cols <- c("Estimate","Decision","DecisionReason","Interpretation","NextCheck")
  expect_identical(summary(r, tolerance=.1)[cols], summary(altered, tolerance=.1)[cols])
})

test_that("contrast reports keep the decision beside its explanation", {
  skip_on_cran()
  f <- display_fit("JML")
  wf <- mfrm_workflow(display_data, "Person", c("Rater","Criterion"), "Score", fit=f)
  tab <- mfrm_contrasts(f, display_w, "Rater", tolerance=.3)$estimates
  md <- render_mfrm_report(wf, facet_contrasts=display_w, contrast_facet="Rater",
                           tolerance=.3, include_rater_cards=FALSE)
  expect_match(md, "D | hold | Not identified | NA", fixed=TRUE)
  expect_match(md, "A21 | hold | Spans both limits", fixed=TRUE)
  expect_match(md, "Contrast checks")
  expect_match(md, "D is not identified. B21 is due for review.", fixed=TRUE)
  expect_true(regexpr("D is not identified", md) < regexpr("Main facet contrasts", md))
  expect_match(md, "shared criteria")
  expect_false(grepl("NonuniqueValue", md))
  skip_if_not_installed("openxlsx")
  file <- tempfile(fileext=".xlsx")
  on.exit(unlink(file))
  export_facets_tables(f, file, criterion_contrasts=display_w, criterion_facet="Rater", tolerance=.3)
  main <- openxlsx::read.xlsx(file, sheet="Main facet contrasts", startRow=3)
  expect_identical(names(main)[1:4], c("Facet","Contrast","Decision","Interpretation"))
  expect_identical(main$Interpretation, tab$Interpretation)
  expect_identical(main$NextCheck, tab$NextCheck)
  expect_equal(main$Estimate, tab$Estimate)
  expect_true(is.na(main$Estimate[1]) && is.finite(main$NonuniqueValue[1]))
  note <- openxlsx::read.xlsx(file, sheet="Main facet contrasts", rows=1, colNames=FALSE)
  expect_match(note[[1]], "NonuniqueValue is arbitrary")
})

test_that("headlines distinguish other checks and fixed contrasts from interval decisions", {
  d <- data.frame(Contrast=c("X","Y","Z"), Status=c("fixed_by_design",
                  "no_finite_contrast_mle","provided"), Lower=c(NA,NA,.3), Upper=c(NA,NA,.6))
  headline <- function(...) .mfrm_contrast_message(.mfrm_contrast_output(...))
  expect_identical(headline(d),
    "X is fixed by design. Z is available with an interval. Y is pending other checks.")
  expect_match(headline(d,.3), "Z is inconclusive")
  expect_match(headline(d,.6), "Z is within tolerance")
  expect_match(headline(d,.3-1e-12), "Z is due for review")
  expect_match(headline(rbind(d,d),.3), "2 contrasts are inconclusive")
  d$Contrast[1L] <- "<script>"
  expect_false(grepl("script",headline(d,.3)))
  expect_match(headline(d,.3), "1 contrast is fixed by design")
})
