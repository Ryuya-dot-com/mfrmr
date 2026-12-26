# Fixed synthetic ratings. 96 scripts with disjoint criteria per rater, and
# 192 scripts with one rater a logit more severe in group B (seed 881000001).
group_case <- function(which = "base") {
  readRDS(testthat::test_path("fixtures", "latent-group-contrasts.rds"))[[which]]
}
group_fit <- function(z, score = "interaction", form = ~ X * G, ...) {
  fit_mfrm(z$d, "Person", c("Rater", "Criterion"), score,
    method = "MML", model = "RSM", person_data = z$p, population_formula = form,
    rating_min = 0, rating_max = 3, ...,
    control = list(quad_points = 81L, mml_integration = "fixed", reltol = 1e-11))
}

# All other datasets, controls and population models need separate fits.
group_baseline <- function() {
  if (is.null(.mfrmr_test_cache$group_baseline)) {
    .mfrmr_test_cache$group_baseline <- group_fit(group_case())
  }
  .mfrmr_test_cache$group_baseline
}

test_that("Same X, standardized and group means use the joint covariance and distinct targets", {
  f <- group_baseline()
  at <- c(-1.5, 0, 1.5)
  # Independent integral and numerical derivative reference for the same ratings.
  for (basis in c("model", "sandwich")) {
    a <- mfrm_group_contrasts(f, "G", "X", at, 0, standardize = c(1, 2, 5), se_type = basis)
    expect_identical(a$Target, c(rep("same_x", 3), "standardized", "group_means"))
    expect_true(all(a$Status == "provided"))
    expect_equal(a$Estimate[c(1:3, 5)], c(-.48565515, .11621578, .71808671, .57454130), tolerance = 1e-5)
    expect_equal(a$SE[c(1:3, 5)], if (basis == "model")
      c(.45338581, .26884250, .46239225, .25887449) else
      c(.50461800, .26310471, .45372224, .25360168), tolerance = 1e-5)
    L <- cbind(0, c(0, 0, 0, 0, .75), 1, c(at, .75, .375))
    expect_equal(a$Estimate, drop(L %*% f$population$coefficients))
    V <- vcov(f, component = "population", se_type = basis)[1:4, 1:4]
    expect_equal(a$SE, sqrt(diag(L %*% V %*% t(L))))
    expect_equal(a$Lower, a$Estimate - qnorm(.975) * a$SE)
    expect_equal(a$Upper, a$Estimate + qnorm(.975) * a$SE)
    expect_lt(a$Lower[2], 0)
    expect_gt(a$Lower[5], 0)
    expect_equal(attr(a, "support", exact = TRUE)$Mean, c(-.375, .375))
    expect_equal(attr(a, "raters", exact = TRUE)$ReferenceN, rep(24L, 4))
    expect_equal(attr(a, "points", exact = TRUE)$FocalN, c(6, 0, 18))
    rev <- mfrm_group_contrasts(f, "G", "X", at, 1, standardize = c(1, 2, 5), se_type = basis)
    expect_equal(rev$Estimate, -a$Estimate)
    expect_equal(rev$Upper, -a$Lower)
  }
})

test_that("Group comparisons preserve factor coding, centering, person identities and fixed SD", {
  z <- group_case()
  expect_warning(f <- group_fit(z, population_sd = 1), "SD fixed at 1")
  a <- mfrm_group_contrasts(f, "G", "X", c(-1, 0, 1), reference = 0)
  z$p$G <- factor(ifelse(z$p$G == 1, "B", "A"), levels = c("B", "A"))
  contrasts(z$p$G) <- contr.sum(2)
  z$p$X <- z$p$X - .5
  z$p <- z$p[96:1, ]
  z$d <- z$d[384:1, ]
  expect_warning(b <- group_fit(z, form = ~ G * X, population_sd = 1), "SD fixed at 1")
  saved <- unserialize(serialize(b, NULL))
  c1 <- mfrm_group_contrasts(saved, "G", "X", c(-1, 0, 1) - .5, reference = "A")
  expect_equal(c1$Estimate, a$Estimate, tolerance = 1e-5)
  expect_equal(c1$SE, a$SE, tolerance = 1e-5)
  expect_true(all(c1$Focal == "B"))
  expect_warning(updated <- update(saved), "SD fixed at 1")
  expect_equal(mfrm_group_contrasts(updated, "G", "X", -.5, "A")$Estimate[1],
               a$Estimate[2], tolerance = 1e-5)
})

test_that("Extrapolation and complete confounding are separate failure modes", {
  z <- group_case()
  z$p$X <- z$p$X + 4 * z$p$G
  f <- group_fit(z)
  expect_true(f$readiness$ready)
  expect_equal(unname(f$population$coefficients["G"]), -3.13068, tolerance = 1e-5)
  a <- mfrm_group_contrasts(f, "G", "X", c(0, 2, 4), 0, standardize = c(1, 2, 1))
  expect_identical(a$Status, c(rep("extrapolation", 4), "provided"))
  expect_true(all(is.na(a[1:4, c("Estimate", "SE", "Lower", "Upper")])))
  expect_equal(a$Estimate[5], .5745413, tolerance = 1e-5)
  z <- group_case()
  f <- group_fit(z, "additive", ~ X + G)
  a <- mfrm_group_contrasts(f, "G", "X", c(0, 3), 0, standardize = c(1, 0))
  expect_identical(a$Status, c("provided", "extrapolation", "provided", "provided"))
  expect_equal(a$Estimate[c(1, 3, 4)], c(.12967272, .12967272, .48597825), tolerance = 1e-5)
  both <- mfrm_group_contrasts(f, "G", "X", c(-3, 3), 0, standardize = c(1, 1))
  expect_equal(both$X[3], 0)
  expect_equal(both$Status[3], "extrapolation")
  i <- match(z$d$Person, z$p$Person)
  z$d$Rater <- paste0("R", 1 + 2 * z$p$G[i] + (as.integer(sub("C", "", z$d$Criterion)) + i) %% 2)
  expect_error(group_fit(z), "rank-deficient.*9 of 10")
})

test_that("Decimal endpoints and counts use the same roundoff allowance", {
  z <- group_case()
  z$p$X <- z$p$X / 5 - .1
  a <- mfrm_group_contrasts(group_fit(z), "G", "X", c(.2, .2 + 1e-8), 0)
  expect_equal(a$Status, c("provided", "extrapolation", "provided"))
  expect_equal(attr(a, "points", exact = TRUE)$ReferenceN, c(6, 0))
  expect_equal(attr(a, "points", exact = TRUE)$FocalN, c(18, 0))
})

test_that("Local support counts distinct people and cannot authorize extrapolation", {
  f <- group_baseline()
  a <- mfrm_group_contrasts(f, "G", "X", c(0, 2), 0, support_radius = .5)
  points <- attr(a, "points", exact = TRUE)
  expect_equal(points$ReferenceN, c(0, 0))
  expect_equal(points$ReferenceNear, c(24, 6))
  expect_equal(points$FocalNear, c(24, 18))
  nearby <- attr(a, "local_raters", exact = TRUE)
  expect_equal(nearby$ReferenceN, rep(c(12, 3), each = 4))
  expect_equal(nearby$FocalN, rep(c(12, 9), each = 4))
  expect_equal(a$Status, c("provided", "extrapolation", "provided"))
  expect_equal(a$Estimate, mfrm_group_contrasts(f, "G", "X", c(0, 2), 0)$Estimate)
  expect_error(mfrm_group_contrasts(f, "G", "X", 0, 0, support_radius = -1), "support_radius")
})

test_that("A single person's ratings cannot sustain a group link or a sandwich direction", {
  z <- group_case()
  i <- match(z$d$Person, z$p$Person)
  separate <- z$p$G[i] == 1 & !(z$d$Person == "P049" & z$d$Rater == "R1")
  z$d$Rater[separate] <- paste0(z$d$Rater[separate], "b")
  expect_warning(f <- group_fit(z), "P049")
  for (type in c("model", "sandwich")) {
    a <- mfrm_group_contrasts(f, "G", "X", -1, 0, se_type = type)
    expect_equal(attr(a, "support", exact = TRUE)$LinkedPersons, c(24L, 1L))
    expect_true(all(a$Status == "single_person_link" & is.na(a$Estimate)))
  }
  z <- group_case()
  z$p$X[] <- -.5
  z$p$X[c(1, 49)] <- 1.5
  f <- group_fit(z)
  x <- c(-.5, 1.5)
  a <- mfrm_group_contrasts(f, "G", "X", x, 0, standardize = c(0, 1), se_type = "sandwich")
  expect_equal(a$Status, c("provided", rep("single_person_regression", 3)))
  expect_true(all(is.na(a[-1, c("Estimate", "SE", "Lower", "Upper")])))
  b <- mfrm_group_contrasts(f, "G", "X", x, 0, standardize = c(1, 0), se_type = "sandwich")
  expect_equal(b$SE[3], a$SE[1])
  expect_true(all(mfrm_group_contrasts(f, "G", "X", x, 0)$Status == "provided"))
})

test_that("Splitting raters preserves the stored design and verifies the ratings", {
  withr::local_options(contrasts = c("contr.treatment", "contr.poly"))
  z <- group_case()
  z$p$G <- as.logical(z$p$G)
  f <- group_fit(z)
  request <- list(group = "G", covariate = "X", at = 0, reference = FALSE,
                  anchor_levels = c("R2", "R3", "R4"), anchor_reason = "Pre-specified")
  a <- do.call(mfrm_group_contrasts, c(list(fit = f), request))
  options(contrasts = c("contr.sum", "contr.poly"))
  b <- summary(unserialize(serialize(f, NULL)), group_contrasts = request)$group_contrasts
  expect_equal(b, a)
  stale <- f
  stale$encoding$retained_data$Criterion[1:2] <- stale$encoding$retained_data$Criterion[2:1]
  expect_error(summary(stale, group_contrasts = request), class = "mfrm_refit_unavailable")
  f$converged <- FALSE
  held <- do.call(mfrm_group_contrasts, c(list(fit = f), request))
  expect_true(all(held$Status == "optimizer_not_converged"))
  expect_false(attr(held, "basis", exact = TRUE)$Refitted)
})

test_that("A missed severity shift does not choose the rater anchors", {
  z <- group_case("dff")
  f <- group_fit(z, "Score", ~ X + G)
  common <- mfrm_group_contrasts(f, "G", "X", 0, 0)
  expect_equal(common$Estimate[1], -.07152542, tolerance = 1e-5)
  expect_equal(attr(common, "raters", exact = TRUE)$ReferenceN, rep(72L, 4))
  mh <- summary(analyze_dff(f, "Rater", "Group", method = "mh", reference = "A",
    focal = "B", min_obs = 10L, p_adjust = "holm", repeated = "screen", threads = 1L))
  expect_equal(mh$mh_persons$UsablePersons[mh$mh_persons$Level == "R1"], c(2, 2))
  expect_false(mh$table$Flagged[mh$table$Level == "R1"])
  anchors <- c("R2", "R3", "R4")
  a <- mfrm_group_contrasts(f, "G", "X", 0, 0, anchor_levels = anchors,
                            anchor_reason = "Invariant in the generating model")
  expect_equal(a$Estimate[1], .24248176, tolerance = 1e-5)
  expect_equal(a$SE[1], .1777893, tolerance = 1e-5)
  expect_true(attr(a, "basis", exact = TRUE)$Refitted)
  z$d$Rater[z$d$Rater == "R1" & z$d$Group == "B"] <- "R1B"
  manual <- group_fit(z, "Score", ~ X + G)
  direct <- mfrm_group_contrasts(manual, "G", "X", 0, 0)
  expect_equal(a$Estimate, direct$Estimate, tolerance = 1e-5)
  expect_equal(a$SE, direct$SE, tolerance = 1e-5)
  expect_error(mfrm_group_contrasts(manual, "G", "X", 0, 0, anchor_levels = "R1"), "both groups")
  expect_error(mfrm_group_contrasts(f, "G", "X", 0, 0, anchor_levels = anchors), "anchor_reason")
})

test_that("Latent group contrasts reject invalid requests and preserve calibration guards", {
  f <- group_baseline()
  expect_error(mfrm_group_contrasts(f, "G", "X", 0, "B"), "reference")
  expect_error(mfrm_group_contrasts(f, "G", "X", NA_real_, 0), "finite")
  expect_error(mfrm_group_contrasts(f, "G", "X", 0, 0, standardize = 0), "weight")
  expect_error(mfrm_group_contrasts(f, "G", "X", 0, 0, standardize = -1), "weight")
  expect_error(mfrm_group_contrasts(f, "G", "X", 0, 0, level = 1), "level")
  expect_error(mfrm_group_contrasts(f, "G", "X", 0, 0, rater_facet = "unknown"), "rater_facet")
  expect_error(summary(f, group_contrasts = list(group = "G")), "named list")
  legacy <- f
  legacy$encoding$pop_predictors <- NULL
  expect_error(mfrm_group_contrasts(legacy, "G", "X", 0, 0), "Refit")
  f$converged <- FALSE
  a <- mfrm_group_contrasts(f, "G", "X", 0, 0)
  expect_true(all(a$Status == "optimizer_not_converged"))
  expect_true(all(is.na(a$Estimate) & is.na(a$SE)))
})

test_that("Stored workflow, summary and reports agree on group estimates and withheld rows", {
  z <- group_case()
  f <- group_baseline()
  spec <- list(group = "G", covariate = "X", at = c(0, 3), reference = 0, support_radius = .5)
  direct <- summary(f, group_contrasts = spec, se_type = "sandwich")$group_contrasts
  wf <- mfrm_workflow(z$d, "Person", c("Rater", "Criterion"), "interaction", fit = f)
  s <- summary(unserialize(serialize(wf, NULL)), group_contrasts = spec, se_type = "sandwich")
  expect_identical(s$report_tables[["Latent group contrasts"]], direct)
  expect_identical(s$report_tables[["Persons near each point by rater"]],
                   attr(direct, "local_raters", exact = TRUE))
  expect_output(print(s), "extrapolation")
  md <- render_mfrm_report(wf, group_contrasts = spec, contrast_se_type = "sandwich",
                           include_rater_cards = FALSE)
  expect_match(md, "Latent group contrasts")
  expect_match(md, "extrapolation")
  expect_match(md, "sandwich")
  expect_match(md, "group_means")
  expect_match(md, "assumed invariant")
  expect_match(md, "Persons near each point by rater")
  expect_error(render_mfrm_report(wf, group_contrasts = spec, rater = "R1"), "fitted assessment")
})
