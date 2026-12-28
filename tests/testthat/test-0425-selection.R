test_that("a contrast cannot discard a stored rule or change a single assignment", {
  d <- expand.grid(id = 1:36, r = c("A", "B"))
  d$y <- c(rep(0:2, 12), rep(rep(0:2, each = 3), 4))
  d <- d[d$r == "A" | d$id %% 3 > 0, ]
  plan <- transform(d[c("id", "r")], Initial = r == "A", Selected = id %% 3 > 0)
  fit <- function(p, rater = NULL)
    suppressWarnings(fit_mfrm(d, "id", "r", "y", method = "MML", population_sd = 1,
      rating_min = 0, rating_max = 2, rating_records = list(plan = p, rater = rater,
        sharing = "score", cutoff = 1)))
  gap <- function(f, s)
    mfrm_contrasts(f, list(ab = c(A = 1, B = -1)), "r", selection = s)$estimates
  rule <- list(assignment = "random", sharing = "score",
               ledger = transform(d[d$r == "A", ], Selected = id %% 3 > 0))
  f <- fit(plan[nrow(plan):1, ])
  expect_identical(gap(f, rule)$SelectionStatus, "candidate")
  expect_error(gap(f, list(assignment = "random", sharing = "random")),
               class = "mfrm_selection_withheld")
  expect_error(gap(f, c(rule, list(probability = rep(.5, 3)))),
               class = "mfrm_selection_withheld")
  # Both raters gave person 1 the same mark.
  changed <- rule
  changed$ledger$r[1] <- "B"
  expect_error(gap(f, changed), class = "mfrm_selection_withheld")
  plan$Selected[plan$id == 1 & plan$r == "B"] <- FALSE
  expect_error(gap(fit(plan, "r"), rule), class = "mfrm_selection_withheld")
})

test_that("a verified universal second reading stays eligible with a matching ledger", {
  # All 3^4 score allocations, with the same labels for raters and criteria.
  d <- expand.grid(id = 1:81, r = c("A", "B"), k = c("A", "B"))
  d$y <- unlist(expand.grid(rep(list(0:2), 4)), use.names = FALSE)
  plan <- transform(d[c("id", "r", "k")], Initial = r == "A", Selected = TRUE)
  for (sharing in c("score", "quota")) {
    records <- list(rater = "r", plan = plan, sharing = sharing,
                    cutoff = if (sharing == "score") 4)
    f <- fit_mfrm(d, "id", c("r", "k"), "y", method = "CML", rating_min = 0,
                  rating_max = 2, rating_records = records)
    rule <- list(assignment = "random", sharing = sharing,
                 ledger = transform(d[d$r == "A", ], Selected = TRUE))
    gap <- function(s = NULL, facet = "r")
      mfrm_contrasts(f, list(ab = c(A = 1, B = -1)), facet, selection = s)
    expect_identical(gap(rule)$estimates$SelectionStatus, "candidate")
    expect_equal(confint(gap(rule)), confint(gap()))
    expect_error(gap(list(assignment = "random", sharing = "random"), "k"),
                 class = "mfrm_selection_withheld")
    rule$ledger$Selected[rule$ledger$id == 1] <- FALSE
    expect_error(gap(rule), class = "mfrm_selection_withheld")
  }
})
