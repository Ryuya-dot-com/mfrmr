test_that("change weights follow direction, group size and escaped identifiers", {
  d <- expand.grid(id=c("a@b","a%40b","c"), ref=1:3, visit=c("z","a"))
  d$set <- ifelse(d$id=="c","B","A")
  s <- mfrm_change_design(d,"id","ref","visit",c("z","a"),"set",c("A","B"))
  expect_equal(length(unique(s$data$ChangeTarget)),6)
  expect_equal(unname(sort(s$contrasts$mean)),c(-.5,-.25,-.25,.25,.25,.5))
  rev <- mfrm_change_design(d,"id","ref","visit",c("a","z"),"set",c("A","B"))
  for (n in names(s$contrasts)) {
    w <- s$contrasts[[n]]
    expect_equal(rev$contrasts[[n]][names(w)],-w)
  }
  d$set[1] <- "other"
  expect_error(mfrm_change_design(d,"id","ref","visit",c("z","a"),"set"),"same group")
})

test_that("planned but absent levels do not withhold other fitted contrasts", {
  d <- expand.grid(ref=1:6,id=letters[1:3],visit=c("pre","post"))
  s <- mfrm_change_design(d,"id","ref","visit",c("pre","post"))
  s$data$score <- (s$data$ref+as.integer(s$data$id)) %% 3
  fit <- fit_mfrm(subset(s$data,id!="c"),"ChangeReference","ChangeTarget","score",
                  method="JML",model="RSM",rating_min=0,rating_max=2,
                  control=list(xtreme=0,jml_penalty="none"))
  out <- mfrm_change_estimates(fit,s)
  expect_identical(out$Status,c("provided","provided","unobserved_contrast_level","unobserved_contrast_level"))
  expect_match(out$Note[3L], "no retained ratings")
  assessed <- mfrm_change_estimates(fit, s, tolerance = .3)
  expect_identical(assessed$Decision[3:4], c("hold", "hold"))
  expect_identical(assessed$Note[3:4], out$Note[3:4])
  expect_identical(assessed$SE, out$SE)
  tests <- mfrm_change_estimates(fit, s, tolerance = .3, p_adjust = "holm")
  expect_identical(tests[names(assessed)], assessed)
  expect_identical(tests$FamilySize, c(3L, 3L, 3L, NA_integer_))
  expect_true(all(is.na(tests$pAdj[3:4])))
  expect_error(mfrm_change_estimates(fit, s, p_adjust = "invalid"), "should be one")
  manual <- mfrm_contrasts(fit,list(a=c("a@pre"=-1,"a@post"=1)),facet="ChangeTarget")$estimates
  expect_equal(out$SE[1],manual$SE[1])
  changed <- mfrm_change_design(d,"id","ref","visit",c("pre","post"), reference_by_occasion=TRUE)
  expect_error(mfrm_change_estimates(fit,changed),"links")
})

test_that("change tests retain missing members and exclude summary contrasts", {
  x <- data.frame(Contrast=c("group:A","group:B","group:C","mean","difference"),
                  Status=c("provided","absent","provided","provided","provided"),
                  Estimate=c(3,NA,-2,1,5), SE=1)
  tab <- mfrmr:::.mfrm_change_tests(x, "holm")
  p <- 2 * pnorm(-c(3,2))
  expect_equal(tab$pValue, c(p[1],NA,p[2],NA,NA))
  expect_equal(tab$pAdj, c(3*p[1],NA,2*p[2],NA,NA))
  x$SE <- 0
  expect_true(all(is.na(mfrmr:::.mfrm_change_tests(x, "holm")$pAdj)))
})
