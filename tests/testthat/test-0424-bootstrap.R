test_that("short runs give diagnostic spread but no apparent 95 percent interval", {
  d <- load_mfrmr_data("example_core")
  start <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  withr::local_seed(96)
  w <- step_mfrm_measure(start, bootstrap = 2L)
  b <- w$bootstrap
  expect_true(all(b$BootstrapAvailable == 2L & is.finite(b$BootstrapSE)))
  expect_true(all(is.na(b$BootLower95) & is.na(b$BootUpper95)))
  expect_true(all(b$BootstrapStatus == "too_few_refits"))
  expect_match(w$bootstrap_reason, "4000 usable")
  expect_match(render_mfrm_report(w, format = "markdown"), "4000 usable")
  old <- w
  old$bootstrap$BootstrapStatus <- old$bootstrap_reason <- NULL
  old$bootstrap$BootLower95 <- 1
  old$bootstrap$BootUpper95 <- 2
  x <- summary(unserialize(serialize(old, NULL)))
  expect_true(all(is.na(x$bootstrap$BootLower95) & is.na(x$bootstrap$BootUpper95)))
  expect_match(x$bootstrap_reason, "Saved percentile")
  expect_equal(x$bootstrap$BootstrapSE, b$BootstrapSE)
})

test_that("effective tail resolution and failed draws govern both bootstrap paths", {
  rule <- mfrmr:::.mfrm_boot_limits
  for (n in c(2L, 39L, 199L, 3999L)) {
    z <- rule(seq_len(n), n)
    expect_identical(z$status, "too_few_refits")
    expect_true(is.na(z$lower) && is.na(z$upper))
  }
  z <- rule(1:4000, 4000)
  expect_identical(z$status, "exploratory")
  expect_equal(c(z$lower, z$upper), c(100.025, 3900.975))
  expect_identical(rule(c(1:4000, NA), 4001)$status, "incomplete_refits")
  expect_identical(rule(rep(1,4000),4000)$status, "unresolved_endpoints")
  expect_identical(rule(1:4000,4000,TRUE)$status, "fixed")
  old <- data.frame(Upper95=1, Usable=19L, Requested=19L, Reason="")
  expect_true(is.na(mfrmr:::.mfrm_reference_check(old)$Upper95))
})

test_that("a final block of one refit preserves the scoring matrix", {
  d <- expand.grid(Person=1:40, Rater=c("A","B"))
  d$Score <- rep(c(0L,0L,1L,1L,0L,1L,0L,1L),each=10L)
  withr::local_seed(151)
  w <- step_mfrm_measure(mfrm_workflow(d,"Person","Rater","Score"), method="CML",bootstrap=65L)
  expect_equal(w$bootstrap$BootstrapRequested, c(65L,65L))
  expect_equal(w$bootstrap$BootstrapAvailable, c(65L,65L))
  expect_true(all(is.na(w$bootstrap$BootUpper95)))
})

test_that("repeated measurement cannot reinterpret an erased missing-value code", {
  d <- load_mfrmr_data("example_core")
  d$Score[1:10] <- 0
  start <- mfrm_workflow(d, "Person", c("Rater","Criterion"), "Score")
  expect_warning(w <- step_mfrm_measure(start, missing_codes=0), "Omitted 10")
  expect_error(step_mfrm_measure(w, missing_codes=FALSE), "original ratings")
  expect_warning(again <- step_mfrm_measure(w), "Omitted 10")
  expect_error(step_mfrm_measure(again, missing_codes=FALSE), "original ratings")
  expect_equal(nobs(step_mfrm_measure(start,missing_codes=FALSE)$fit),768L)
})
