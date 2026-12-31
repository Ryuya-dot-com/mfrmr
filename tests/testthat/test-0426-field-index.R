test_that("native parsers read the first exact name and retain legacy defaults", {
  fit <- make_toy_fit()
  ds <- fit$encoding
  ctrl <- fit$control
  run <- mfrmr:::mfrm_cpp_fast_fit_spec
  ref <- run(ds, ctrl)

  old <- unserialize(serialize(ds, NULL))
  old[c("facet_prior_centered", "facet_is_interaction", "step_group0", "n_step_groups",
        "step_cat_min", "step_cat_max", "person_anchor")] <- NULL
  extra <- structure(list(FALSE, FALSE, FALSE, FALSE),
                     names = c("", NA_character_, "\u8a55\u70b9", "person"))
  renamed <- c(extra, rev(old), list(person0 = FALSE, person_anchor = NULL, person_anchor = 1))
  expect_identical(run(renamed, c(rev(ctrl), list(maxit = "unused"))), ref)
  expect_identical(run(ds, list(maxit = NULL, maxit = "unused")), run(ds, list()))
  expect_identical(run(ds, unname(ctrl)), run(ds, list()))

  for (bad in list(list(), unname(ds), c(list(person0 = NULL), ds))) {
    expect_error(run(bad, ctrl), "expected 'integer' actual 'NULL'")
  }
  expect_error(run(c(list(person0 = FALSE), ds), ctrl), "expected 'integer' actual 'logical'")
  expect_error(run(c(list(person_anchor = numeric()), ds), ctrl), "Invalid person anchor vector length")
  expect_error(run(ds, c(list(maxit = integer()), ctrl)), "Expected single integer value")
  expect_error(run(ds, list(warm_init = 1L)), "expected 'double' actual 'integer'")

  # An unused name after the final match must not trigger a translation error.
  bad_name <- rawToChar(as.raw(255))
  Encoding(bad_name) <- "bytes"
  unreadable <- structure(list(TRUE), names = bad_name)
  expect_identical(run(ds, c(ctrl, list(warm_init = numeric()), unreadable)), ref)
  expect_error(run(ds, c(unreadable, ctrl)), "bytes")
  expect_identical(run(ds, ctrl), ref)
})

test_that("batch indexes and pre-fit errors stay with the correct input", {
  fit <- make_toy_fit()
  ds <- fit$encoding
  ctrl <- fit$control
  other <- rev(ds)
  other$score0 <- rev(ds$score0)
  short <- rev(ctrl)
  short$maxit <- 1L
  run <- mfrmr:::mfrm_cpp_fast_fit_spec
  ref <- list(run(ds, ctrl), run(other, short))
  expect_false(identical(ref[[1]]$loglik, ref[[2]]$loglik))
  expect_identical(mfrmr:::mfrm_cpp_fast_batch_warm_list(
    list(ds, other), list(ctrl, short), 2L), ref)

  flags <- c(list(pre_errors = c(NA_character_, "held"), pre_errors = NULL), rev(ctrl))
  by_list <- mfrmr:::mfrm_cpp_fast_batch_list(list(ds, other), flags, 2L)
  by_matrix <- mfrmr:::mfrm_cpp_fast_batch_shared_design(
    rev(ds), cbind(ds$score0, other$score0), flags, 2L)
  expect_identical(by_matrix, by_list)
  expect_identical(by_list[[1]], ref[[1]])
  expect_identical(by_list[[2]]$error, "held")
})

test_that("only a single MML fit requests posterior-only output", {
  fit <- make_core_mml()
  ctrl <- c(list(posterior_only = TRUE, warm_init = fit$xi), fit$control)
  out <- mfrmr:::mfrm_cpp_fast_fit_spec(fit$encoding, ctrl)
  expect_identical(names(out), c("EAP", "PosteriorSD"))
  full <- mfrmr:::mfrm_cpp_fast_batch_list(list(fit$encoding), ctrl, 1L)[[1]]
  expect_identical(full, mfrmr:::mfrm_cpp_fast_fit_spec(fit$encoding, ctrl[-1]))
})
