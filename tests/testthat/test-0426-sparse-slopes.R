test_that("CR1S uses a square-root delta method and person degrees of freedom", {
  d <- load_mfrmr_data("example_core")
  names(d)[names(d) == "Criterion"] <- "Task"
  # Of three raters and three tasks, assign two of each to every person.
  i <- match(d$Person, unique(d$Person)) - 1L
  j <- match(d$Rater, unique(d$Rater))
  k <- match(d$Task, unique(d$Task))
  d <- d[j <= 3L & k <= 3L & j != i %% 3L + 1L & k != (i %/% 3L) %% 3L + 1L, ]
  f <- fit_mfrm(d, "Person", c("Rater", "Task"), "Score", model = "GMFRM",
    slope_facet = c("Task", "Rater"), step_facet = "Rater", rating_min = 1, rating_max = 4)
  expect_true(f$readiness$ready)
  expect_equal(c(f$n_person, f$n_obs, f$n_free_par), c(48, 192, 16))
  expect_identical(f$population$mode, "fixed")
  raw <- confint(f, "slopes", level = .9, se_type = "sandwich")
  expect_null(attr(raw, "adjustment", exact = TRUE))
  expect_identical(raw, confint(f, "slopes", level = .9, se_type = "sandwich", adjustment = "none"))
  ci <- confint(f, "slopes", level = .9, se_type = "sandwich", adjustment = "CR1S")
  multiplier <- sqrt((48 / 47) * (191 / 176))
  expect_equal(attr(ci, "adjustment", exact = TRUE),
    list(method = "CR1S", scale = "sqrt", persons = 48, ratings = 192,
         parameters = 16, multiplier = multiplier, df = 47, critical = stats::qt(.95, 47)))
  p <- f$slopes
  half <- stats::qnorm(.95) * p$SandwichSE / p$Estimate
  expect_identical(rownames(ci), paste(p$Facet, p$Level, sep = ":"))
  expect_identical(dimnames(ci), dimnames(raw))
  expect_equal(unname(raw[, 1]), exp(log(p$Estimate) - half))
  expect_equal(unname(raw[, 2]), exp(log(p$Estimate) + half))
  shift <- stats::qt(.95, 47) * multiplier * p$SandwichSE / (2 * p$Estimate)
  expect_equal(unname(ci[, 1]), p$Estimate * (1 - shift)^2)
  expect_equal(unname(ci[, 2]), p$Estimate * (1 + shift)^2)
  expect_true(all(ci[, 1] > 0 & ci[, 1] < p$Estimate & ci[, 2] > p$Estimate))

  # The final task's log slope is minus the sum of its free coordinates.
  v <- f$xi_covariance_sandwich
  idx <- grep("^LogSlope:Task:", rownames(v))
  omitted <- setdiff(rownames(ci)[p$Facet == "Task"], sub("^LogSlope:", "", rownames(v)[idx]))
  a <- exp(-sum(f$xi[idx]))
  h <- stats::qt(.95, 47) * multiplier * sqrt(sum(v[idx, idx])) / 2
  expect_equal(as.numeric(ci[omitted, ]), a * (1 + c(-h, h))^2)
  # A lower endpoint below zero on the square-root scale is unavailable.
  large <- f
  large$slopes$SandwichSE[1] <- 10 * large$slopes$Estimate[1]
  partial <- confint(large, parm = c(3, 1), component = "slopes",
                     se_type = "sandwich", adjustment = "CR1S")
  expect_true(all(is.na(partial[2, ])) && all(is.finite(partial[1, ])))
  expect_identical(unname(attr(partial, "reason_code")), "sqrt_lower_nonpositive")
  expect_identical(names(attr(partial, "reason_code")), rownames(ci)[1])
  saved <- unserialize(serialize(f, NULL))
  w <- mfrm_workflow(d, "Person", c("Rater", "Task"), "Score", fit = saved)
  ids <- c("Rater:R03", "Task:Content")
  selected <- confint(w, parm = ids, level = .9, component = "slopes",
    se_type = "sandwich", adjustment = "CR1S")
  expect_identical(rownames(selected), ids)
  expect_equal(attr(selected, "adjustment", exact = TRUE), attr(ci, "adjustment", exact = TRUE))
  expect_equal(selected[, 1], ci[ids, 1])
  expect_equal(selected[, 2], ci[ids, 2])
  expect_identical(raw, confint(saved, "slopes", level = .9, se_type = "sandwich"))
})

test_that("CR1S counts free population parameters and leaves other methods unchanged", {
  d <- load_mfrmr_data("example_core")
  fit <- function(data = d, ...) fit_mfrm(data, "Person", c("Rater", "Criterion"), "Score",
    model = "GMFRM", slope_facet = "Rater", step_facet = "Common",
    rating_min = 1, rating_max = 4, ...)
  adjusted <- function(f) confint(f, "slopes", se_type = "sandwich", adjustment = "CR1S")
  f <- make_rater_slopes()
  expect_true(f$readiness$ready)
  expect_equal(c(f$n_person, f$xi_layout$n_xi, f$n_free_par), c(48, 11, 13))
  model <- confint(f, "slopes")
  adj <- adjusted(f)
  expect_equal(attr(adj, "adjustment", exact = TRUE)$multiplier, sqrt((48 / 47) * (767 / 755)))
  expect_identical(model, confint(f, "slopes", se_type = "model"))
  expect_error(confint(f, "slopes", adjustment = "CR1S"))
  expect_error(confint(f, "facets", se_type = "sandwich", adjustment = "CR1S"))
  expect_error(confint(f, "slopes", se_type = "sandwich", adjustment = "unknown"))
  jml <- fit(method = "JML")
  penalized <- fit(control = list(slope_prior_sd = 1))
  expect_equal(penalized$control$slope_l2_pen, 1)
  expect_error(adjusted(jml))
  expect_error(adjusted(penalized))
  d$Weight <- 1 + .1 * (d$Rater == "R01")
  weighted <- fit(d, weight = "Weight")
  expect_error(adjusted(weighted))
})

test_that("CR1S refuses exhausted person degrees of freedom and unobserved steps", {
  d <- load_mfrmr_data("example_core")
  fit <- function(x, slope) fit_mfrm(x, "Person", c("Rater", "Criterion"), "Score",
    model = "GMFRM", slope_facet = slope, step_facet = "Rater", rating_min = 1, rating_max = 4)
  # 22 persons and 22 free parameters, despite 352 positive-weight rows.
  f <- fit(d[d$Person %in% unique(d$Person)[1:22], ], c("Criterion", "Rater"))
  expect_true(f$readiness$ready)
  expect_equal(c(f$n_person, f$n_free_par), c(22, 22))
  expect_true(all(is.finite(confint(f, "slopes", se_type = "sandwich"))))
  expect_error(confint(f, "slopes", se_type = "sandwich", adjustment = "CR1S"),
    "CR1S|persons|parameters")
  expect_error(confint(f, "slopes", se_type = "sandwich", adjustment = "CR1p"),
    "CR1p|persons|parameters")

  d$Score[d$Rater == "R01" & d$Score == 4L] <- 3L
  held <- suppressWarnings(fit(d, "Rater"))
  expect_true("unobserved_step_category" %in% held$readiness$reason_codes)
  expect_error(confint(held, "slopes", se_type = "sandwich", adjustment = "CR1S"))
  expect_error(confint(held, "slopes", se_type = "sandwich", adjustment = "CR1p"))
})

test_that("CR1S protects against duplicate ratings and invalid adjustment requests", {
  d <- load_mfrmr_data("example_core")
  fit <- function(d) fit_mfrm(d, "Person", c("Rater","Criterion"), "Score",
    model = "GMFRM", slope_facet = "Rater", step_facet = "Common",
    rating_min = 1, rating_max = 4, method = "MML")
  repeated <- suppressWarnings(fit(rbind(d, d[1, ])))
  expect_error(confint(repeated, "slopes", se_type = "sandwich", adjustment = "CR1S"),
               "repeated")
  g <- make_rater_slopes()
  expect_error(confint(g, "slopes", se_type = "sandwich", adjustment = c("CR1S", "none")))
  expect_error(confint(g, "slopes", se_type = "sandwich", adj = "CR1S"), "Unused")
  expect_error(confint(g, "slopes", se_type = "profile", adjustment = "CR1S"))
  expect_error(confint(g, "slopes", se_type = "sandwich", adjustment = "CR1S", level = 1))
})

test_that("CR1p uses the full free dimension, person scores and log limits", {
  set.seed(426)
  speech <- expand.grid(Speaker = 1:100, Rater = LETTERS[1:3],
                        Task = paste0("T", 1:3), stringsAsFactors = FALSE)
  mark <- round(5 + rnorm(100)[speech$Speaker] + rnorm(nrow(speech), sd = 1.4))
  speech$Score <- pmax(2, pmin(8, mark)) + c(A = 0, B = -1, C = 1)[speech$Rater]
  f <- fit_mfrm(speech, "Speaker", c("Rater", "Task"), "Score", rating_min = 1,
    rating_max = 9, model = "GMFRM", slope_facet = "Rater", step_facet = "Common")
  expect_true(f$readiness$ready)
  expect_equal(c(f$n_obs, f$n_person, f$xi_layout$n_xi, f$n_free_par), c(900, 100, 13, 15))
  regular <- confint(f, "slopes")
  ids <- c("Rater:C", "Rater:A")
  adj <- function(x) confint(x, parm = ids, component = "slopes", level = .9,
                              se_type = "sandwich", adjustment = "CR1p")
  ci <- adj(f)
  expect_identical(rownames(ci), ids)
  expect_equal(attr(ci, "adjustment", exact = TRUE),
    list(method = "CR1p", scale = "log", persons = 100, ratings = 900,
         parameters = 15, multiplier = sqrt(100 / 85), df = Inf, critical = stats::qnorm(.95)))
  # C is constrained. The off-diagonal covariance contributes twice.
  idx <- grep("^LogSlope:", names(f$xi))
  v <- f$xi_covariance_sandwich[idx, idx]
  a <- exp(c(-sum(f$xi[idx]), unname(f$xi[idx[1L]])))
  h <- stats::qnorm(.95) * sqrt((100 / 85) * c(sum(v), unname(v[1, 1])))
  expect_equal(unname(ci[, 1]), a * exp(-h))
  expect_equal(unname(ci[, 2]), a * exp(h))
  expect_equal(unname(sqrt(ci[, 1] * ci[, 2])), a)
  expect_identical(regular, confint(f, "slopes"))
  saved <- unserialize(serialize(f, NULL))
  w <- mfrm_workflow(speech, "Speaker", c("Rater", "Task"), "Score", fit = saved)
  expect_identical(adj(w), ci)
  # Overflow or underflow must never turn into a one-sided interval.
  bad <- saved
  bad$slopes$SandwichSE[1L] <- 1e4
  held <- adj(bad)
  expect_true(all(is.na(held[2L, ])) && all(is.finite(held[1L, ])))
  expect_identical(attr(held, "reason_code"), c("Rater:A" = "adjusted_limits_unavailable"))
  expect_error(confint(f, "slopes", adjustment = "CR1p"), "sandwich")
  expect_error(confint(f, "slopes", se_type = "sandwich", adjustment = "CR1P"), "CR1p")
  expect_error(confint(f, "population", se_type = "sandwich", adjustment = "CR1p"), "slopes")
})
