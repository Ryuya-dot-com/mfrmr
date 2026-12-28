test_that("CML anchor nesting follows rater IDs even when the first two internal slots change", {
  set.seed(51)
  d <- expand.grid(Person = 1:100, Rater = LETTERS[1:5])
  eta <- rnorm(100)[d$Person] - c(1, -1, 0, .1, .1)[d$Rater]
  d$Score <- rbinom(nrow(d), 1, plogis(eta))
  fit <- function(fixed, levels = LETTERS[1:5]) {
    dd <- d
    dd$Rater <- factor(dd$Rater, levels = levels)
    fit_mfrm(dd, "Person", "Rater", "Score", method = "CML",
             anchors = data.frame(Facet = "Rater", Level = fixed, Anchor = 0))
  }
  simple <- fit(c("A", "B", "C"))
  ref <- anova(simple, fit(c("A", "B")))$lrt
  expect_equal(ref$df, 1L)
  for (ord in list(LETTERS[1:5], c("C", "D", "A", "B", "E"))) {
    nested <- compare_mfrm(simple, fit(c("A", "B"), ord), nested = TRUE)
    expect_equal(nested$lrt$pValue, ref$pValue, tolerance = 1e-10)
    other <- fit(c("C", "D"), ord)
    expect_gt(other$loglik, simple$loglik)
    expect_warning(no_test <- anova(simple, other), "not nested")
    expect_null(no_test$lrt)
    expect_true(no_test$comparison_basis$ic_comparable)
  }
})

test_that("PCM and GPCM compare step restrictions by owner, with their affine offsets", {
  d <- load_mfrmr_data("example_core")
  fac <- c("Rater", "Criterion")
  reversed <- d
  for (col in c("Person", fac)) reversed[[col]] <- factor(d[[col]], rev(sort(unique(d[[col]]))))
  fit <- function(data, levels, model, facets = fac, value = -.6) {
    fit_mfrm(data, "Person", facets, "Score", model = model, step_facet = "Criterion",
             step_constraints = data.frame(Level = levels, From = 1, To = 2, Value = value),
             slope_facet = if (model == "GPCM") "Rater", spec = list(gpcm_scale_unit = "constraints"))
  }
  for (m in c("PCM", "GPCM")) {
    restricted <- fit(d, c("Accuracy", "Content"), m)
    freer <- fit(reversed, "Accuracy", m, rev(fac))
    expect_equal(anova(restricted, freer)$lrt$df, 1L)
    for (other in list(fit(reversed, "Organization", m), fit(reversed, "Accuracy", m, value = -.5))) {
      expect_warning(no_test <- anova(restricted, other), "not nested")
      expect_null(no_test$lrt)
    }
  }
})

test_that("a common-step first model cannot hide incompatible PCM owners later in a chain", {
  d <- load_mfrmr_data("example_core")
  fac <- c("Rater", "Criterion")
  shared <- data.frame(Level = c("R01", "R02"), From = 1, To = 2, Group = "first")
  common <- fit_mfrm(d, "Person", fac, "Score")
  partial <- fit_mfrm(d, "Person", fac, "Score", "PCM", step_facet = "Rater", step_constraints = shared)
  other <- fit_mfrm(d, "Person", fac, "Score", "PCM", step_facet = "Criterion")
  expect_true(all(diff(c(common$loglik, partial$loglik, other$loglik)) > 0))
  expect_equal(anova(common, partial)$lrt$df, 5L)
  chain <- compare_mfrm(common, partial, other, nested = TRUE, warn_constraints = FALSE)
  expect_true(chain$comparison_basis$ic_comparable)
  expect_null(chain$lrt)
})

test_that("pair steps and interactions follow both named coordinates", {
  set.seed(51)
  d <- expand.grid(Person = 1:100, Criterion = c("A:B", "B", "C"), Rater = c("A", "A:B", "R"))
  eta <- rnorm(100)[d$Person]
  p <- cbind(1, exp(eta + .8), exp(2 * eta))
  u <- runif(nrow(d)) * rowSums(p)
  d$Score <- 1L + (u > 1) + (u > 1 + p[, 2L])
  fac <- c("Rater", "Criterion")
  additive <- fit_mfrm(d, "Person", fac, "Score", "PCM", step_formula = ~ Rater + Criterion,
                       facet_interactions = fac)
  for (col in fac) d[[col]] <- factor(d[[col]], rev(levels(d[[col]])))
  pair <- fit_mfrm(d, "Person", rev(fac), "Score", "PCM", step_formula = ~ Rater:Criterion,
                   facet_interactions = rev(fac))
  expect_equal(anova(additive, pair)$lrt$df, 4L)
  expect_false(.mfrm_interactions_contained(list(list(facet_a = "A:B", facet_b = "C", q = 1L)),
                                            list(list(facet_a = "A", facet_b = "B:C", q = 1L))))
})
