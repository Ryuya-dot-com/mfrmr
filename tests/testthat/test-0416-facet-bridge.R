bridge_ratings <- function(side = 0L) {
  x <- readRDS(testthat::test_path("fixtures", "jml-one-shared-essay.rds"))
  d <- data.frame(x[1:3], Score = x$r001)
  d$G <- ifelse(d$Person == "P30", side, as.integer(d$Rater %in% c("R4", "R5", "R6")))
  d
}

bridge_fit <- function(d, formula = ~ G, facets = c("Rater", "Criterion"), ...) {
  fit_mfrm(d, "Person", facets, "Score", method = "MML", rating_min = 1, rating_max = 5,
    population_formula = formula, person_data = unique(d[c("Person", "G")]), warn_connectivity = FALSE, ...)
}

# Only the unmodified, grouped panel with P30 on side 0 is used twice.
bridge_baseline <- function() {
  if (is.null(.mfrmr_test_cache$bridge_baseline)) {
    .mfrmr_test_cache$bridge_baseline <- bridge_fit(bridge_ratings())
  }
  .mfrmr_test_cache$bridge_baseline
}

bridge_weights <- list(panel = setNames(rep(c(-1, 1), each = 3) / 3, paste0("R", 1:6)),
                       within = c(R2 = 1, R1 = -1),
                       both = c(R2 = 1, R1 = -1, R5 = 1, R4 = -1))

test_that("A single person can identify a panel gap without supporting sandwich inference", {
  for (side in 0:1) {
    d <- bridge_ratings(side)
    # With P30 absent, moving both group means and their corresponding
    # raters by -0.5 and +0.5 preserves every remaining linear predictor.
    X <- model.matrix(~ G + Rater + Criterion, d,
                      contrasts.arg = list(Rater = "contr.sum", Criterion = "contr.sum"))
    keep <- d$Person != "P30"
    expect_equal(qr(X)$rank, 10L)
    expect_equal(qr(X[keep, ])$rank, 9L)
    move <- (d$G - .5) - (as.numeric(d$Rater %in% c("R4", "R5", "R6")) - .5)
    expect_equal(sum(move != 0), 12L)
    expect_true(all(move[keep] == 0))
    f <- if (side == 0L) bridge_baseline() else bridge_fit(d)
    model <- mfrm_contrasts(f, bridge_weights, "Rater")
    expect_identical(summary(model)$SinglePerson, c(TRUE, FALSE, FALSE))
    expect_true(all(summary(model)$Status == "provided"))
    expect_equal(coef(model)[[1]], c(-1.422946, .497367)[side + 1L], tolerance = 1e-5)
    expect_equal(summary(model)$SE[1], c(1.133949, .913078)[side + 1L], tolerance = 1e-5)
    expect_match(summary(model, tolerance = .3)$Note[1], "depends on one person")
    expect_identical(attr(confint(model), "single_person"), "panel")
    expect_output(print(model), "depends on one person")
    sw <- mfrm_contrasts(f, bridge_weights, "Rater", se_type = "sandwich", tolerance = .3)
    tab <- summary(sw)
    expect_identical(tab$Status, c("single_person_facet", "provided", "provided"))
    expect_identical(tab$SinglePerson, summary(model)$SinglePerson)
    expect_identical(tab$Decision[1], "hold")
    expect_match(tab$NextCheck[1], "Sandwich interval withheld")
    expect_true(all(is.na(c(coef(sw)[1], tab$SE[1], confint(sw, level = .9)[1, ],
                            vcov(sw)[1, ], vcov(sw)[, 1]))))
    expect_equal(attr(confint(sw), "reason_code")[[1]], "single_person_facet")
    w <- sw$weights[-1, ]
    # Each centered rater location depends on P30, but these two contrasts
    # cancel the lost direction. Check them in the five free coordinates.
    expect_true(all(is.na(vcov(f, facet = "Rater", se_type = "sandwich"))))
    A <- w %*% contr.sum(6L)
    V <- vcov(f, component = "design", se_type = "sandwich")[1:5, 1:5]
    expect_equal(vcov(sw)[-1, -1], A %*% V %*% t(A))
    expect_equal(coef(sw)[-1], coef(model)[-1])
    # Many people have raters on both sides, but only one identifies
    # the between-panel component. A shared-person count cannot detect it.
    mixed <- mfrm_contrasts(f, list(mixed = c(R1 = -2, R2 = 1, R4 = 1)), "Rater",
                            se_type = "sandwich")$estimates
    expect_gt(mixed$SharedPersons, 1L)
    expect_equal(mixed$Status, "single_person_facet")
    # Only the rater contrast changes in this direction.
    criterion <- mfrm_contrasts(f, list(C21 = c(C2 = 1, C1 = -1)), "Criterion", se_type = "sandwich")
    expect_false(criterion$estimates$SinglePerson)
    expect_true(is.finite(criterion$estimates$SE))
  }
  saved <- sw
  saved$estimates$SinglePerson <- NULL
  expect_warning(summary(saved), class = "mfrm_population_link_warning")
})

test_that("Support follows the population terms, repeated persons, basis and anchors", {
  d <- bridge_ratings()
  common <- bridge_fit(d, ~ 1)
  grouped <- bridge_baseline()
  cmp <- mfrm_contrasts(common, bridge_weights, "Rater", se_type = "sandwich",
                        population_alternative = grouped)
  p <- summary(cmp, type = "population")
  expect_equal(cmp$estimates$SharedPersons[1], 1)
  expect_false(any(p$SinglePerson))
  expect_identical(p$AlternativeSinglePerson, c(TRUE, FALSE, FALSE))
  expect_true(is.na(p$SignReversed[1]) && is.na(p$Change[1]))
  expect_true(all(is.finite(p$Change[-1])))
  gap <- function(f) mfrm_contrasts(f, bridge_weights[1], "Rater", se_type = "sandwich")
  pcm <- bridge_fit(d[nrow(d):1, ], facets = c("Criterion", "Rater"), model = "PCM", step_facet = "Criterion")
  expect_identical(gap(pcm)$estimates$Status, "single_person_facet")
  copy <- d[d$Person == "P30", ]
  twice <- bridge_fit(rbind(d, copy), spec = list(repeated_ratings = "independent"))
  expect_identical(gap(twice)$estimates$Status, "single_person_facet")
  copy$Person <- "P61"
  two <- bridge_fit(rbind(d, copy))
  expect_identical(gap(two)$estimates$Status, "provided")
  loo <- mfrm_contrasts(two, bridge_weights[1], "Rater", se_type = "sandwich", leave_one_out = "shared")
  influence <- summary(loo, type = "influence")
  expect_equal(nrow(influence), 2L)
  expect_true(all(influence$SinglePerson & !influence$BaselineSinglePerson))
  expect_true(all(is.na(influence$SEChange) & !influence$Comparable))
  for (facet in c("Person", "Rater")) {
    ids <- if (facet == "Person") c("P01", "P60") else c("R1", "R4")
    anchors <- data.frame(Facet = facet, Level = ids, Anchor = c(-.2, .2))
    fixed <- bridge_fit(d, anchors = anchors)
    expect_identical(gap(fixed)$estimates$Status, "provided")
    if (facet == "Person") {
      sensitivity <- mfrm_anchor_sensitivity(fixed, bridge_weights[1], "Rater")
      expect_identical(sensitivity$SinglePerson, c(FALSE, TRUE, TRUE))
    }
  }
})

test_that("GPCM location support respects which terms receive the slope", {
  d <- bridge_ratings()
  for (style in c("full_predictor", "ability_only")) {
    f <- bridge_fit(d, model = "GPCM", step_facet = "Criterion", slope_facet = "Criterion",
                    spec = list(slope_type = style))
    # A common nonzero row multiplier cancels. Varying the multiplier
    # only on the group mean breaks its alias with the panel shift.
    X <- model.matrix(~ G + Rater + Criterion, d)
    if (style == "ability_only") X[, 1:2] <- f$alpha_obs * X[, 1:2]
    lost <- qr(X[d$Person != "P30", ])$rank < ncol(X)
    expect_identical(lost, style == "full_predictor")
    tab <- mfrm_contrasts(f, bridge_weights, "Rater", se_type = "sandwich")$estimates
    expect_identical(tab$SinglePerson, c(lost, FALSE, FALSE))
    expect_identical(tab$Status[1], if (lost) "single_person_facet" else "provided")
  }
})
