joint_case <- function() {
  z <- readRDS(testthat::test_path("fixtures", "latent-group-contrasts.rds"))$base
  i <- match(z$d$Person, z$p$Person)
  last <- z$d$Criterion %in% c("C3", "C4")
  # Only P001 breaks the allocation rule for the last two criteria.
  pair <- (1 - 2 * z$p$G[i]) * z$p$X[i] + 2.5
  z$d$Rater <- paste0("R", pair + last)
  z$d$Rater[i == 1 & last] <- "R3"
  z
}

joint_fit <- function(z, ...) {
  fit_mfrm(z$d, "Person", c("Rater", "Criterion"), "interaction",
    method = "MML", model = "RSM", rating_min = 0, rating_max = 3,
    person_data = z$p, population_formula = ~ X * G, ...)
}

test_that("Only contrasts lost from the joint design depend on one person", {
  z <- joint_case()
  M <- model.matrix(~ X * G, z$p)
  i <- match(z$d$Person, z$p$Person)
  B <- cbind(M[i, ], -contr.sum(5)[factor(z$d$Rater), ], -contr.sum(4)[factor(z$d$Criterion), ])
  expect_equal(qr(B)$rank, 11L)
  expect_equal(qr(M[-1, ])$rank, 4L)
  expect_equal(qr(B[i != 1, ])$rank, 10L)
  # This perturbation leaves every other person's linear predictors unchanged.
  v <- c(0, 1, 0, -2, -2, -1, 0, 1, .5, .5, -.5)
  expect_equal(unname(which(drop(B %*% v) != 0)), which(i == 1 & z$d$Criterion %in% c("C3", "C4")))
  at <- c(-1.5, 0, 1.5)
  w <- c(1, 0, 1)
  means <- colMeans(M[z$p$G == 1, ]) - colMeans(M[z$p$G == 0, ])
  L <- rbind(cbind(0, 0, 1, at), c(0, 0, 1, 0), means)
  lost <- unname(drop(L %*% v[1:4]) != 0)
  expect_identical(lost, c(TRUE, FALSE, TRUE, FALSE, FALSE))

  f <- joint_fit(z)
  model <- mfrm_group_contrasts(f, "G", "X", at, 0, standardize = w)
  expect_identical(attr(model, "single_person", exact = TRUE), lost)
  expect_true(all(model$Status == "provided" & is.finite(model$SE)))
  robust <- mfrm_group_contrasts(f, "G", "X", at, 0, standardize = w, se_type = "sandwich")
  expect_identical(attr(robust, "single_person", exact = TRUE), lost)
  expect_equal(robust$Status, ifelse(lost, "single_person_regression", "provided"))
  expect_true(all(is.na(robust[lost, c("Estimate", "SE", "Lower", "Upper")])))
  expect_equal(robust$Estimate[!lost], model$Estimate[!lost])
  expect_equal(robust$SE[!lost], c(.2307523, .2307523, .2261665), tolerance = 1e-5)
  fig <- plot(f, "group_contrasts", group_contrasts = list(group = "G",
    covariate = "X", at = at, reference = 0, standardize = w), se_type = "both")
  expect_identical(fig$data$Status, c(model$Status, robust$Status))
  expect_identical(fig$data$SinglePerson, rep(lost, 2))
  expect_true(all(is.na(fig$data$Estimate[fig$data$SinglePerson & fig$data$SEType == "sandwich"])))
  asym <- mfrm_group_contrasts(f, "G", "X", at, 0, standardize = c(1, 0, 2), se_type = "sandwich")
  expect_equal(asym$Status[4], "single_person_regression")

  z$p$X <- z$p$X - .5
  z$p$G <- factor(z$p$G, labels = c("A", "B"))
  contrasts(z$p$G) <- contr.sum(2)
  z$d <- z$d[nrow(z$d):1, ]
  rev <- mfrm_group_contrasts(joint_fit(z), "G", "X", at - .5, "B", standardize = w, se_type = "sandwich")
  expect_equal(rev$Status, robust$Status)
  expect_equal(rev$Estimate, -robust$Estimate, tolerance = 1e-5)
})

test_that("A duplicate rating is not a second person and near dependence is not exact", {
  z <- joint_case()
  compare <- function(f) mfrm_group_contrasts(f, "G", "X", 1.5, 0, se_type = "sandwich")$Status[1]
  twice <- z
  twice$d <- rbind(z$d, z$d[z$d$Person == "P001", ])
  expect_equal(compare(joint_fit(twice, spec = list(repeated_ratings = "independent"))),
               "single_person_regression")
  two <- z
  two$d$Rater[two$d$Person == "P002" & two$d$Criterion %in% c("C3", "C4")] <- "R3"
  expect_equal(compare(joint_fit(two)), "provided")
  z$p$X[2] <- z$p$X[2] + 1e-8
  expect_equal(compare(joint_fit(z)), "provided")
})

test_that("Identification follows the fitted constraints and the split rater design", {
  z <- joint_case()
  fixed <- joint_fit(z, anchors = data.frame(Facet = "Rater", Level = c("R1", "R5"), Anchor = 0))
  expect_equal(mfrm_group_contrasts(fixed, "G", "X", 1.5, 0, se_type = "sandwich")$Status[1], "provided")
  # Swapping the two outer raters in group B breaks the alias until they are split.
  b <- z$p$G[match(z$d$Person, z$p$Person)] == 1
  z$d$Rater[b] <- c("R5", "R2", "R3", "R4", "R1")[factor(z$d$Rater[b])]
  f <- joint_fit(z)
  at <- c(-1.5, 0, 1.5)
  pooled <- mfrm_group_contrasts(f, "G", "X", at, 0, se_type = "sandwich")
  expect_true(all(pooled$Status == "provided"))
  split <- mfrm_group_contrasts(f, "G", "X", at, 0, se_type = "sandwich",
    anchor_levels = c("R2", "R3", "R4"), anchor_reason = "Only inner raters shared")
  expect_true(attr(split, "basis", exact = TRUE)$Refitted)
  expect_equal(split$Status, c("single_person_regression", "provided", "single_person_regression", "provided"))
})
