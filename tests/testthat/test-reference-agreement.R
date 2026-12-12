test_that("reference grades use declared distances and preserve denominators", {
  d <- data.frame(tape=1:4, grade=c("C","A",NA,"B"))
  r <- data.frame(tape=1:3, grade=c("A","C","B"))
  compare <- function(ref) interrater_agreement(d, unit="tape", score="grade",
    categories=c("C","B","A"), reference=ref)
  out <- compare(r)
  expect_s3_class(out, "mfrm_agreement")
  expect_output(print(out), "reference grades")
  expect_equal(unlist(out$summary, use.names=FALSE), c(4,3,3,2,0,0,0,1,1,2,0))
  expect_error(compare(r[c(1,1),]),"one reference")
  expect_error(compare(transform(r,grade="D")), "outside")
  empty <- compare(r[FALSE,])$summary
  expect_equal(empty$Compared,0)
  expect_true(all(is.na(empty[c("Exact","WithinOne","MeanAbsoluteError","MeanHarshness")])))
  expect_error(interrater_agreement(d, by="tape"),"reference table")
  expect_error(interrater_agreement(d, reference=r, weights="linear"),"distances")
  expect_error(interrater_agreement(d, reference=r, metric="kappa"),"distances")
})

test_that("reference grades match by multiple keys and retain missing groups", {
  d <- data.frame(id=c(1,1,1,2), task=c("a","b","a","a"), judge=c("X","X","Y","Z"),
                  phase=c(1,1,2,2), grade=c("C","B","A",NA))
  ref <- data.frame(id=1, task=c("b","a"), expert=c("B","B"))
  x <- interrater_agreement(d, unit=c("id","task"), score="grade", rater="judge",
       reference=ref, reference_score="expert", categories=c("C","B","A"), by="phase")
  expect_equal(x$summary$MeanHarshness,c(.5,-1,NA))
  expect_equal(x$summary$WithinOne,c(1,1,NA))
  expect_equal(x$summary$Compared,c(2,1,0))
  expect_identical(x$summary$judge,c("X","Y","Z"))
  expect_error(interrater_agreement(d,unit="id",score="grade",reference=ref,
    reference_score="expert"), "ordered categories")
})

test_that("a fit supplies the score key, retained rows and complete rubric", {
  d <- expand.grid(tape=1:6, judge=letters[1:2])
  d$grade <- (d$tape + as.integer(d$judge)) %% 3
  f <- fit_mfrm(d,"tape","judge","grade",method="JML")
  ref <- data.frame(tape=1:6, grade=1)
  tab <- interrater_agreement(f, reference=ref, by="judge")$summary
  expect_equal(tab$Compared, c(6,6))
  expect_equal(tab$MeanAbsoluteError, c(2/3,2/3))
  expect_null(interrater_agreement(f)$settings$reference_score)
})
