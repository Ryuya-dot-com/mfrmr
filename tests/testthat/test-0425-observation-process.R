.observation_gap <- function(fit, selection = NULL) {
  mfrm_contrasts(fit, list(ab = c(A = 1, B = -1)), "r", selection = selection)$estimates
}

test_that("equal overlap cannot cancel a score-dependent retention ratio", {
  # All four binary pairs occur 80 times. Only B's retention varies.
  p <- expand.grid(a = 0:1, b = 0:1, i = 1:80)
  full <- data.frame(id = seq_len(nrow(p)), r = rep(c("A", "B"), each = nrow(p)), y = c(p$a, p$b))
  plan <- transform(full[c("id", "r")], Initial = r == "A", Selected = TRUE)
  random <- list(assignment = "random", sharing = "random")
  fit <- function(keep, missing) {
    d <- full[full$r == "A" | keep[full$id], ]
    fit_mfrm(d, "id", "r", "y", rating_min = 0, rating_max = 1, method = "CML",
             rating_records = list(plan = plan, rater = "r", sharing = "random",
                                   dependence = "independent", missing = missing))
  }
  balanced <- fit(p$i <= 50, "random")
  expect_equal(.observation_gap(balanced, random)$Estimate, 0, tolerance = 1e-7)
  for (removed in 0:1) {
    f <- fit(p$b != removed | p$i <= 20, "score")
    expect_equal(f$n_obs, balanced$n_obs)
    expect_equal(-diff(f$facets$Estimate), (1 - 2 * removed) * log(4), tolerance = 1e-6)
    expect_true("score_dependent_missing" %in% f$readiness$reason_codes)
    expect_error(.observation_gap(f), class = "mfrm_selection_withheld")
    expect_error(.observation_gap(f, random), class = "mfrm_selection_withheld")
    expect_true(all(is.na(confint(f))))
    expect_true(all(is.na(tidy(f, "facets")$std.error)))
    expect_error(make_anchor_table(f), "score_dependent_missing")
  }
  # A complete, reconciled calibration has no lost scores to condition on.
  all <- rep(TRUE, nrow(p))
  expect_equal(confint(fit(all, "score")), confint(fit(all, "none")))
  expect_true(all(is.finite(make_anchor_table(balanced)$Anchor)))
})

test_that("retention of the first mark and selection for the next one are distinct", {
  set.seed(42591)
  n <- 1800L
  theta <- rnorm(n)
  rate <- function() {
    p <- exp(cbind(0, theta + .6, 2 * theta))
    p <- p / rowSums(p)
    u <- runif(n)
    as.integer(u > p[, 1]) + as.integer(u > p[, 1] + p[, 2])
  }
  full <- data.frame(id = seq_len(n), r = rep(c("A", "B"), each = n), y = c(rate(), rate()))
  ledger <- transform(full[full$r == "A", ], Selected = y <= 1)
  d <- full[full$r == "A" | ledger$Selected[full$id], ]
  plan <- transform(d[c("id", "r")], Initial = r == "A", Selected = ledger$Selected[id])
  rec <- list(sharing = "score", cutoff = 1, rater = "r", dependence = "independent",
              missing = "random", plan = plan[nrow(plan):1, ])
  s <- list(assignment = "random", sharing = "score", ledger = ledger[n:1, ])
  omit <- runif(n) < .5
  fit <- function(x, records = rec, method = "MML")
    suppressWarnings(fit_mfrm(x, "id", "r", "y", method = method, rating_min = 0, rating_max = 2,
                              rating_records = records, population_sd = if (method == "MML") 1))
  lost_first <- d[!(d$r == "A" & omit[d$id]), ]
  lost_second <- d[!(d$r == "B" & omit[d$id]), ]
  bad <- fit(lost_first)
  expect_equal(sum(bad$person_intervals$by_person$Observed == 0), 274)
  expect_true("initial_ratings_unavailable" %in% bad$readiness$reason_codes)
  expect_error(.observation_gap(bad), class = "mfrm_selection_withheld")
  expect_error(.observation_gap(bad, s), class = "mfrm_selection_withheld")
  partial <- rec
  partial$rater <- NULL
  expect_true("initial_ratings_unavailable" %in% fit(lost_first, partial)$readiness$reason_codes)
  partial <- rec
  partial$plan$Initial <- NULL
  expect_error(.observation_gap(fit(lost_first, partial)), class = "mfrm_selection_withheld")
  expect_true(fit(d, partial)$readiness$ready)
  for (x in list(d, lost_second)) {
    f <- fit(x)
    by <- f$person_intervals$by_person
    expect_equal(sum(by$InitialObserved), n)
    expect_equal(sum(by$AdditionalPlanned), 1245)
    expect_equal(sum(by$AdditionalObserved), nrow(x) - n)
    g <- .observation_gap(f, s)
    expect_identical(g$SelectionStatus, "candidate")
    expect_equal(g[c("Estimate", "Lower", "Upper")], .observation_gap(f)[c("Estimate", "Lower", "Upper")])
    expect_true(g$Lower < 0 && g$Upper > 0)
  }
  expect_equal(g$MatchedBlocks, 623)
  changed <- s
  changed$ledger$y[1] <- (changed$ledger$y[1] + 1) %% 3
  expect_error(.observation_gap(f, changed), class = "mfrm_selection_withheld")
  expect_error(.observation_gap(fit(lost_second, NULL), s), class = "mfrm_selection_withheld")
  expect_error(.observation_gap(fit(lost_second, method = "CML"), s), class = "mfrm_selection_withheld")
  rec$missing <- "unknown"
  expect_error(.observation_gap(fit(lost_second), s), class = "mfrm_selection_withheld")

  # Same calibration design, now losing a score according to its own value.
  selective <- full[!(full$r == "B" & full$y == 2 & full$id %% 7 != 0), ]
  rec <- list(plan = full[c("id", "r")], rater = "r", sharing = "random", missing = "score")
  for (m in c("CML", "MML", "JML", "JML_jeffreys")) {
    x <- fit(selective, rec, m)
    expect_true("score_dependent_missing" %in% x$readiness$reason_codes)
    expect_true(all(is.na(x$facets$ModelSE)))
    expect_error(.observation_gap(x), class = "mfrm_selection_withheld")
  }
})

test_that("a missing second criterion is reconciled by key in criterion PCM", {
  d <- expand.grid(id = 1:81, r = c("A", "B"), k = c("A", "B"))
  d$y <- unlist(expand.grid(rep(list(0:2), 4)), use.names = FALSE)
  d$Selected <- (d$y[1:81] + d$y[162 + 1:81])[d$id] <= 2
  d <- d[d$r == "A" | d$Selected, ]
  plan <- transform(d[c("id", "r", "k", "Selected")], Initial = r == "A")
  rec <- list(plan = plan, rater = "r", sharing = "score", cutoff = 2, missing = "random")
  s <- list(assignment = "random", sharing = "score", ledger = d[d$r == "A", ])
  fit <- function(x) suppressWarnings(fit_mfrm(x, "id", c("r", "k"), "y", method = "MML",
    population_sd = 1, model = "PCM", step_facet = "k", rating_min = 0, rating_max = 2, rating_records = rec))
  d$y[d$r == "B" & d$k == "A" & d$id %% 2 == 0] <- NA
  f <- fit(d)
  expect_identical(.observation_gap(f, s)$SelectionStatus, "candidate")
  expect_equal(.observation_gap(f, s), .observation_gap(fit(d[!is.na(d$y), ]), s))
  # A lost assignment must appear on the plan even if its mark was dropped.
  rec$plan <- plan[!is.na(d$y), ]
  expect_error(.observation_gap(fit(d), s), class = "mfrm_selection_withheld")
})
