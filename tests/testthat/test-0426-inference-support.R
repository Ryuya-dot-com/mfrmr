# Seeds were chosen to expose a reference-dependent decision. These are
# invariance checks, not estimates of power or error rates.
dff_location_example <- function(groups) {
  n <- if (groups == 2L) 90L else 120L
  set.seed(if (groups == 2L) 16L else 427L)
  d <- expand.grid(Person = seq_len(n), Rater = paste0("R", 1:3), stringsAsFactors = FALSE)
  d$Group <- LETTERS[1L + (d$Person - 1L) %/% (n / groups)]
  theta <- rnorm(n, 0, .7)
  d$Score <- simulate_mfrm_ratings(theta[d$Person] - c(R1 = -.5, R2 = 0, R3 = .5)[d$Rater],
                                  c(-1, 0, 1), uniforms = runif(nrow(d)))
  d
}

test_that("MML split tests require a free common shift in the actual population design", {
  for (g in 2:3) {
    d <- dff_location_example(g)
    p <- unique(d[c("Person", "Group")])
    p$x <- sin(p$Person)
    p$Form <- factor(p$Group)
    fit <- function(formula) fit_mfrm(d, "Person", "Rater", "Score", method = "MML",
      population_formula = formula, person_data = p, rating_min = 0, rating_max = 3,
      control = list(quad_points = 31L))
    labels <- if (g == 2L) c("AB", "BA") else c("ABC", "ACB", "BAC", "BCA", "CAB", "CBA")
    compare <- function(f, order, ...) {
      x <- d
      x$Group <- strsplit(order, "")[[1L]][match(x$Group, LETTERS)]
      analyze_dff(f, "Rater", "Group", data = x, ...)
    }
    for (f in list(fit(~ 0), fit(~ 0 + x))) {
      for (order in labels) for (purify in c(FALSE, TRUE)) {
        a <- compare(f, order, method = "mml_lrt", purify = purify)
        expect_true(all(a$table$InferenceStatus == "review_required" &
                        a$table$InferenceReason == "population_location_constrained"))
        expect_true(all(is.na(c(a$table$Statistic, a$table$pAdj, a$table$Contrast,
                                a$table$Flagged, a$table$SandwichPAdj, a$pairwise$pAdjGlobal,
                                a$pairwise$Contrast, a$group_estimates$Estimate))))
        if (purify) expect_identical(a$purification$iterations, 0L)
      }
      a <- compare(f, labels[1L], method = "mml_lrt", anchor_levels = "R1")
      expect_identical(summary(unserialize(serialize(a, NULL)))$table, a$table)
      expect_true(all(is.na(a$table$pValue)))
      expect_true(any(is.finite(compare(f, labels[1L], method = "cml_lrt")$table$pValue)))
    }
    # Full indicator coding spans the constant even without an intercept.
    common <- fit(~ 1)
    coded <- fit(~ 0 + Form)
    for (purify in c(FALSE, TRUE)) {
      a <- compare(common, labels[1L], method = "mml_lrt", purify = purify)
      expect_true(all(is.finite(a$table$pAdj)))
      for (order in labels) {
        b <- compare(coded, order, method = "mml_lrt", purify = purify)
        expect_equal(a$table$Statistic, b$table$Statistic, tolerance = 1e-5)
        expect_equal(a$table$pAdj, b$table$pAdj, tolerance = 1e-5)
        expect_identical(a$table$Flagged, b$table$Flagged)
        if (g == 2L) expect_equal(a$table$Contrast, b$table$Contrast * if (order == "AB") 1 else -1,
                                  tolerance = 1e-5)
      }
    }
  }
})

test_that("changing the reference cannot restore a constrained location", {
  d <- dff_location_example(2L)
  f <- fit_mfrm(d, "Person", "Rater", "Score", population_formula = ~ 0, rating_min = 0, rating_max = 3)
  pair <- function(fit, data, ref) analyze_dff(fit, "Rater", "Group", data = data,
    method = "mml_lrt", reference = ref, focal = setdiff(c("A", "B"), ref))
  varying <- transform(d, Group = ifelse((Person + (Rater == "R1")) %% 2L == 0L, "A", "B"))
  for (ref in c("A", "B")) {
    expect_true(all(pair(f, d, ref)$table$InferenceReason == "population_location_constrained"))
    expect_true(all(pair(f, varying, ref)$table$InferenceReason == "population_location_constrained"))
  }
  expect_warning(fixed <- fit_mfrm(d, "Person", "Rater", "Score", population_sd = 1,
                                    rating_min = 0, rating_max = 3), "Person population fixed")
  expect_true(any(is.finite(pair(fixed, d, "A")$table$pAdj)))
  expect_true(all(pair(fixed, varying, "A")$table$InferenceReason == "population_location_constrained"))
})

test_that("coefficient and testlet sandwich inference uses person support for each target", {
  d <- load_mfrmr_data("example_core")
  w <- list(target = c(R04 = 1, R01 = -1), control = c(R01 = 1, R02 = -1))
  fs <- c("Rater", "Criterion")
  anc <- data.frame(Facet = "Rater", Level = "R01", Anchor = 0)
  for (n in 1:2) {
    z <- subset(d, Rater != "R04" | Person %in% sprintf("P%03d", seq_len(n)))
    f <- fit_mfrm(z, "Person", fs, "Score", method = "MML", anchors = anc)
    te <- function(v, ...) fit_mfrm_testlet(z, "Person", "Rater", fs, "Score",
                                            fixed_testlet_variance = v, ...)
    fits <- list(f, te(0))
    if (n == 1L) fits <- c(fits, list(te(.2), te(0, anchors = anc)))
    for (obj in fits) {
      model <- mfrm_contrasts(obj, w, "Rater")
      sw <- mfrm_contrasts(obj, w, "Rater", se_type = "sandwich")
      expect_identical(model$estimates$SinglePerson, c(n == 1L, FALSE))
      expect_true(all(is.finite(model$estimates$SE)))
      expect_identical(sw$estimates$Status, c(if (n == 1L) "single_person_facet" else "provided", "provided"))
      expect_true(is.finite(sw$estimates$SE[2L]))
      ci <- confint(obj, se_type = "sandwich")
      tab <- tidy(obj, "facets", se_type = "sandwich")
      r <- which(tab$term == "R04" & tab$facet == "Rater")
      V <- vcov(obj, facet = "Rater", se_type = "sandwich")
      if (n == 1L) {
        expect_true(all(is.na(c(vcov(sw)[1L, ], vcov(sw)[, 1L], V["R04", ], V[, "R04"],
                               tab$std.error[r], tab$sandwich.se[r], tab$conf.low[r], tab$conf.high[r]))))
        expect_identical(tab$inference_reason[r], "single_person_facet")
        expect_identical(attr(ci, "reason_code")[["Rater:R04"]], "single_person_facet")
      } else {
        expect_true(all(is.finite(c(V["R04", ], sw$estimates$SE))))
      }
    }
    ci <- confint(f, parm = "Rater:R04", se_type = "sandwich")
    target <- mfrm_contrasts(f, w, "Rater", se_type = "sandwich")$estimates
    expect_equal(as.numeric(ci), c(target$Lower[1], target$Upper[1]))
    if (n == 1L) {
      # Fixing the population mean and centering the raters together
      # identify the last rater even after all their ratings are removed.
      fixed <- te(0, fixed_population_mean = 0)
      expect_false(any(mfrm_contrasts(fixed, w, "Rater")$estimates$SinglePerson))
    }
  }
})

test_that("testlet contrast units do not determine whether a direction is fixed", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                        fixed_testlet_variance = 0)
  v <- c(R04 = 1, R01 = -1)
  for (se in c("model", "sandwich")) {
    ct <- mfrm_contrasts(f, list(full = v, small = v * 1e-13), "Rater", se_type = se)
    expect_identical(ct$estimates$Status, rep("provided", 2L))
    expect_equal(ct$estimates$SE[2L] * 1e13, ct$estimates$SE[1L])
    expect_equal(vcov(ct)[2L, 2L] * 1e26, vcov(ct)[1L, 1L])
    expect_equal(vcov(ct)[2L, 1L] * 1e13, vcov(ct)[1L, 1L])
  }
})

test_that("fixed population SD leaves a separate reason for a held mean", {
  d <- load_mfrmr_data("example_core")
  expect_warning(f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    population_formula = ~ 1, population_sd = 1, rating_records = list(dependence = "halo")),
    "SD fixed")
  bounds <- confint(f, component = "population")
  expect_true(all(is.na(bounds)))
  expect_true(all(c("local_dependence", "population_variance_fixed") %in% attr(bounds, "reason_code")))
  expect_identical(attr(confint(f, component = "population", parm = "Pop:(Intercept)"),
                        "reason_code"), "local_dependence")
})
