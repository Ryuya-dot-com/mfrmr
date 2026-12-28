test_that("person predictions retain the calibration origin and unsupported offsets stop", {
  d <- load_mfrmr_data("example_core")
  p <- unique(d[c("Person", "Group")])
  p$z <- 2 + as.integer(p$Group == "B")
  p$fixed <- rep(c(-.8, .8), length.out = nrow(p))
  fit <- function(f) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                               population_formula = f, person_data = p)
  expect_error(fit(~ I(z - mean(z))), "scale")
  expect_error(fit(~ I(scale(z))), "scale")
  expect_error(fit(~ I(as.numeric(as.factor(z)))), "as.factor")
  expect_error(fit(~ z + offset(fixed)), "offset")
  expect_error(fit(~ z + stats::offset(fixed)), "offset")

  m <- unserialize(serialize(fit(~ scale(z, scale = FALSE)), NULL))
  p$centered <- p$z - mean(p$z)
  ref <- fit(~ centered)
  x <- data.frame(Person = c("N1", "N2", "N3"), Rater = "R01", Criterion = d$Criterion[1])
  q <- data.frame(Person = x$Person, z = c(2, 3, 3))
  q$centered <- q$z - mean(p$z)
  for (type in c("link", "response")) {
    single <- predict(m, x[1, ], type = type, person_data = q)
    batch <- predict(m, x, type = type, person_data = q)
    expect_equal(as.numeric(single), as.numeric(batch[1]))
    expect_equal(batch, predict(ref, x, type = type, person_data = q))
  }
  # A pre-fix frozen bundle retains only the deparsed formula.
  legacy <- unclass(mfrm_calibration_bundle(m, "prior"))
  legacy$sha256 <- NULL
  legacy$specification$population_formula <- "~ z + offset(fixed)"
  legacy$manifest[["specification_sha256"]] <- mfrmr:::.mfrm_sha256(legacy$specification)
  legacy$sha256 <- mfrmr:::.mfrm_sha256(legacy)
  class(legacy) <- "mfrm_calibration_bundle"
  expect_error(score_mfrm_bundle(legacy, d), "offset")
  m$encoding$pop_terms <- terms(model.frame(~ I(z - mean(z)), p))
  expect_error(predict(m, x, type = "link", person_data = q), "scale")
  m$encoding$pop_terms <- terms(model.frame(~ z + offset(fixed), p))
  expect_error(summary(m), "offset")
})

test_that("explanatory facet formulas use the same prediction rules", {
  d <- load_mfrmr_data("example_core")
  r <- data.frame(Rater = sprintf("R%02d", 1:4), z = 1:4, fixed = c(-1, 1, -1, 1))
  fit <- function(f) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                               facet_formulas = list(Rater = f), facet_data = list(Rater = r))
  expect_error(fit(~ I(z - mean(z))), "scale")
  expect_error(fit(~ z + offset(fixed)), "offset")
  m <- fit(~ scale(z))
  x <- data.frame(Person = d$Person[1], Rater = c("a", "b"), Criterion = d$Criterion[1])
  q <- data.frame(Rater = x$Rater, z = c(2, 4))
  pred <- function(rows) predict(m, x[rows, ], type = "link", facet_data = list(Rater = q))
  expect_equal(as.numeric(pred(1)), as.numeric(pred(1:2)[1]))
  m$encoding$explanatory_meta$Rater$terms <- terms(model.frame(~ z + offset(fixed), r))
  expect_error(pred(1), "offset")
})
