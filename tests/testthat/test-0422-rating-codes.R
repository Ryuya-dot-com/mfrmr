test_that("a declared decimal rubric preserves unused steps, missingness and the calibration", {
  mfrm_rating_codes <- mfrmr:::.mfrm_rating_codes
  levels <- seq(1, 4, .5)
  expect_identical(mfrm_rating_codes(c("1", "1.50", "2.5", "0.0", "N", NA), levels,
      missing_codes = c(0, "N")), c(0L, 1L, 3L, NA_integer_, NA_integer_, NA_integer_))
  expect_identical(mfrm_rating_codes(c(.3, .1+.2, .6), seq(0, 1, .1)), c(3L, 3L, 6L))
  expect_equal(mfrm_rating_codes(c(.25, 2), c(.25, .5, 1, 2)), c(0, 3))
  expect_error(mfrm_rating_codes(c(1, 2.01), levels), "row 2")
  expect_error(mfrm_rating_codes(c(1, 2.01), c(2, 1)), "strictly")
  expect_error(mfrm_rating_codes(1, c(1, 1)), "distinct")
  expect_error(mfrm_rating_codes(1, c(.3, .1+.2)), "distinct")
  expect_error(mfrm_rating_codes(1, levels, 1), "overlaps")
  expect_error(mfrm_rating_codes(1, c(.3, 1), .1 + .2), "overlaps")
  expect_identical(mfrm_rating_codes(.1 + .2, levels, .3), NA_integer_)
  expect_error(mfrm_rating_codes(NaN, levels), "row 1")
  expect_error(mfrm_rating_codes(factor(1), levels), "factor")
  expect_error(mfrm_rating_codes(Sys.Date(), levels, 99), "plain")
  x <- load_mfrmr_data("example_core")
  f <- function(x) fit_mfrm(x, "Person", c("Rater","Criterion"), "Score",
                            rating_min=1, rating_max=4, method="CML")
  a <- f(x)
  x$Score <- 1 + .5 * (x$Score - 1)
  expect_error(f(x), "rating_levels")
  x$Score <- mfrm_rating_codes(x$Score, seq(1, 2.5, .5)) + 1L
  b <- f(x)
  expect_equal(a$loglik, b$loglik)
  expect_equal(a$facets, b$facets)
})

test_that("missing numeric text is matched before scoring and identifiers remain literal", {
  d <- load_mfrmr_data("example_core")
  fac <- c("Rater", "Criterion")
  run <- function(v) {
    x <- d
    x$Score[x$Person == "P001"] <- v
    suppressWarnings(mfrm_analysis(x, "Person", fac, "Score", missing_codes = 0,
      expected_design = d[c("Person",fac)], cut_scores = 2.5))
  }
  a <- run(NA_integer_)
  b <- run("0.0")
  expect_equal(glance(b)$n_obs, 752L)
  expect_equal(b$fit$person, a$fit$person)
  expect_equal(summary(b)$decisions, summary(a)$decisions)
  expect_equal(b$gtheory$n_obs, a$gtheory$n_obs)
  expect_equal(b$fit$rating_min, 1)
  expect_equal(sum(b$fit$encoding$row_events$Reason == "missing_code"), 16)
  x <- data.frame(P = c("099","99.0","99","0"), R = "A", S = c("99.0"," 9.9e1 ","1","2"))
  y <- mfrmr:::.mfrm_recode_fit_input(x, "P", "R", "S", 99)
  expect_identical(y$P, c("099","99.0",NA,"0"))
  expect_identical(y$S, c(NA,NA,"1","2"))
  expect_equal(mfrmr:::.mfrm_recode_fit_input(x, "P", "R", "S", TRUE)$P, x$P)
})

test_that("agreement compares declared or observed decimal grades within machine precision", {
  a <- data.frame(Person=1:4, Rater="A", Score=c(.3,.6,.7,.3))
  b <- transform(a, Rater="B", Score=seq(0,1,.1)[c(4,7,8,4)])
  x <- rbind(a,b)
  expect_warning(obs <- interrater_agreement(x), "unequal step spacing")
  expect_equal(obs$summary$Estimate[1], 1)
  expect_equal(length(obs$settings$categories), 3)
  dec <- interrater_agreement(x, categories=seq(0,1,.1))
  expect_equal(dec$summary$Estimate[1], 1)
  expect_equal(dec$pairwise$ExactAgreement, 1)
  expect_equal(interrater_agreement(a, reference=b, categories=seq(0,1,.1))$summary$Exact, 1)
  x$Score[1] <- .30000001
  expect_error(interrater_agreement(x, categories=seq(0,1,.1)), "outside")
  expect_error(interrater_agreement(x, categories=c(.3, .30000002)), "outside")
  expect_equal(interrater_agreement(transform(x, Score=rep(c(.30,.31), each=4)),
    categories=c(.30,.31), metric="exact")$summary$Estimate[1], 0)
})

test_that("raw agreement uses named columns and the same person and rater keys as calibration", {
  x <- expand.grid(Person=1:2, Rater=c("A","B"), Criterion=c("X","Y"))
  x$Score <- c(1,4,4,1,2,3,3,2)
  d <- function(z) describe_mfrm_data(x,"Person",c("Rater","Criterion"),"Score",
                                      context_facets=z)$agreement
  expect_identical(d("Criterion")$summary, d(c("Person","Criterion"))$summary)
  expect_identical(d("Criterion")$settings$context_facets, c("Person","Criterion"))
  a <- data.frame(Person=1:6, Rater="A", Score=seq(1,3.5,.5))
  expect_error(interrater_agreement(rbind(a,transform(a,Rater="A "))), "Repeated ratings")
  expect_error(interrater_agreement(cbind(x,Score=x$Score)), "duplicate names")
  x <- data.frame(Person=c(1e15+1,1e15+2,21,21,31,31),Rater=rep(c("A","B"),3),Score=c(1,1,1,2,2,1))
  expect_error(interrater_agreement(x), "Unsafe numeric ID")
  x$Person <- sprintf("%.0f", x$Person)
  expect_equal(interrater_agreement(x)$summary$Estimate[1], 0)
})
