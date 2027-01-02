test_that("testlet refinement reuses an exact grid only at the current parameter point", {
  d <- expand.grid(Criterion = 1:2, Rater = 1:2, Person = 1:5)
  d$Score <- with(d, (Person + Rater + Criterion) %% 3L)
  a <- .testlet_prepare_data(d, testlet = "Rater", facets = c("Rater", "Criterion"))
  lay <- .testlet_param_layout(a)
  par <- seq(-.3, .6, length.out = lay$n_par)
  q <- lapply(list(q0 = 7L, q1 = 5L, q2 = 3L), .testlet_gauss_hermite)
  kernel <- .testlet_kernel
  n <- 0L
  make <- .testlet_grid_evaluator
  env <- new.env(parent = environment(make))
  environment(make) <- env
  env$.testlet_kernel <- function(...) {
    n <<- n + 1L
    kernel(...)
  }
  evaluate <- make(a, lay)
  ref <- .testlet_eval_objective(a, lay, par, q)
  reduced <- evaluate(par, q, scores = FALSE)
  expect_null(reduced$person_scores_free)
  expect_identical(reduced, ref[names(reduced)])
  expect_identical(evaluate(par, q), ref)
  expect_identical(n, 1L)

  shifted <- weighted <- q
  shifted$q0$nodes[1] <- q$q0$nodes[1] + .125
  weighted$q1$weights <- rev(c(q$q1$weights[-1], q$q1$weights[1]))
  for (grid in list(shifted, weighted)) {
    other <- .testlet_eval_objective(a, lay, par, grid)
    expect_false(identical(other$loglik, ref$loglik))
    expect_identical(evaluate(par, grid), other)
  }
  expect_identical(evaluate(par, q), ref)
  expect_identical(n, 3L)

  boundary <- par
  boundary[lay$idx_v1] <- 0
  expect_identical(evaluate(boundary, q), .testlet_eval_objective(a, lay, boundary, q))
  expect_identical(evaluate(par, q), ref)
  expect_identical(n, 5L)
  b <- a
  b$csr$entry_weight[1] <- .5
  expect_identical(make(b, lay)(par, q), .testlet_eval_objective(b, lay, par, q))
  expect_identical(n, 6L)
})
