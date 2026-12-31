test_that("testlet point decisions and two-sided probability screens have separate rules", {
  d <- load_mfrmr_data("example_core")
  pilot <- d[d$Person %in% head(unique(d$Person), 12L), ]
  fit <- fit_mfrm_testlet(pilot, testlet = "Rater", facets = c("Rater", "Criterion"),
    rating_min = 1, rating_max = 4, quad_points = 11L, inner_quad_points = 7L,
    include_fair = FALSE)
  decide <- function(level, cut = 0, newdata = NULL) {
    predict(fit, newdata, type = "decision", level = level, cut_scores = list(logit = cut))
  }
  a <- decide(.95)
  b <- decide(.90)
  i <- match("P001", a$Person)
  expect_true(a$PassProb[i] > .95 && a$PassProb[i] < .975)
  expect_equal(a$ClearPassMin[i], .975)
  expect_equal(b$ClearPassMin[i], .95)
  expect_identical(a$Certainty[i], "Borderline")
  expect_identical(b$Certainty[i], "ClearPass")
  expect_identical(a$Decision[i], "Pass")
  for (nm in c("Estimate", "SD", "Category", "Decision", "PassProb"))
    expect_identical(a[[nm]], b[[nm]])

  for (x in list(a, b)) {
    s <- attr(x, "summary")
    expect_true(all(x$CutLogit == 0 & x$DecisionRule == "EAP >= logit cut"))
    expect_match(s$ProbabilityBasis, "Normal posterior approximation")
    expect_equal(s$CertaintyAvailable, nrow(x))
    expect_true(all(x$CertaintyLevel == s$CertaintyLevel &
      x$ClearPassMin == s$ClearPassMin & x$ClearFailMax == s$ClearFailMax))
    expect_equal(s$ClearPass + s$Borderline + s$ClearFail, s$CertaintyAvailable)
    # Independently classify the normal limits on the logit scale.
    z <- qnorm((1 - s$CertaintyLevel) / 2, lower.tail = FALSE)
    expect_identical(x$Certainty == "ClearPass", x$Estimate - z * x$SD >= 0)
    expect_identical(x$Certainty == "ClearFail", x$Estimate + z * x$SD <= 0)
    expect_identical(x$Decision == "Pass", x$Estimate >= 0)
  }
  # Equality passes. A numerically unresolved difference leaves the point
  # pending while its probability can still be screened.
  tie <- decide(.95, a$Estimate[i])
  near <- decide(.95, a$Estimate[i] + 1e-13)
  expect_identical(tie$Decision[i], "Pass")
  expect_equal(tie$PassProb[i], .5)
  expect_true(is.na(near$Decision[i]) && is.na(near$Category[i]))
  expect_identical(near$Certainty[i], "Borderline")
  expect_gt(attr(near, "summary")$CertaintyAvailable, attr(near, "summary")$DecisionEligible)
  expect_error(decide(1e-20), "certainty thresholds")

  incoming <- pilot[1:2, ]
  incoming$Person <- c("new", "missing")
  incoming$Score[2] <- NA_integer_
  both <- decide(.95, c(low = 0, high = 1), incoming)
  expect_identical(both$Decision_low, decide(.95, 0, incoming)$Decision)
  expect_identical(both$Certainty_high, decide(.95, 1, incoming)$Certainty)
  expect_true(all(both$CutLogit_low == 0 & both$CutLogit_high == 1))
  expect_true(all(attr(both, "summary")$CertaintyAvailable == 1))
  empty <- attr(decide(.95, 0, incoming[2, ]), "summary")
  expect_equal(empty$CertaintyAvailable, 0L)
  expect_true(all(is.na(empty[c("ClearPass", "Borderline", "ClearFail")])))
})
