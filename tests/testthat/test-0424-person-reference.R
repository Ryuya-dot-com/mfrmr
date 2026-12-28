test_that("conditional Fair endpoints use conditional ability curvature on a fragile link", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  odd <- as.integer(sub("P", "", d$Person)) %% 2L == 1L
  d <- d[d$Person == "P001" | odd == (d$Rater %in% c("R03", "R04")), ]
  d$Score[d$Person == "P001"] <- 4L
  f <- suppressWarnings(fit_mfrm(d, "Person", fs, "Score", method = "JML_jeffreys"))
  expect_true(f$readiness$ready)
  p <- f$person[f$person$Person == "P029", ]
  plan <- unique(d[fs])
  fc <- f$facets
  # Independent response probabilities at the common item-step origin.
  offset <- function(z) fc$Estimate[match(z$Rater,fc$Level)] + fc$Estimate[match(z$Criterion,fc$Level)]
  moments <- function(theta, rows) {
    w <- exp(sweep(outer(theta-offset(rows), 0:3), 2, c(0,cumsum(f$steps$Estimate))))
    prob <- w/rowSums(w)
    list(y=drop(prob%*%1:4), v=drop(prob%*%((1:4)^2)-(prob%*%1:4)^2))
  }
  se <- 1/sqrt(sum(moments(p$Estimate, d[d$Person == "P029", ])$v))
  expect_equal(p$ConditionalSE, se, tolerance=1e-7)
  expect_gt(p$ModelSE, 2*se)
  expect_equal(diff(as.numeric(confint(f, "Person:P029", component="person"))),
               2*qnorm(.975)*p$ModelSE)
  for (a in list(plan, plan[plan$Rater %in% c("R03","R04"), ],
                       plan[plan$Rater %in% c("R01","R02"), ])) {
    target <- fair_average_table(f, reference_plan=a, fair_se=TRUE)
    ci <- confint(target, parm="P029")
    expect_equal(ci,target$reference_scores[target$reference_scores$Person=="P029", ])
    expect_identical(ci$Uncertainty,"conditional_normal_ability_interval")
    expected <- vapply(p$Estimate+c(-1,1)*qnorm(.975)*se,function(t) mean(moments(t,a)$y),0)
    expect_equal(c(ci$Lower,ci$Upper), expected, tolerance=1e-7)
  }
})

test_that("fixed and extreme people retain their own interval reasons on both scales", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  plan <- unique(d[fs])
  f <- fit_mfrm(d,"Person",fs,"Score")
  anchors <- data.frame(Facet="Person",Level=f$person$Person,Anchor=f$person$Estimate)
  fixed <- fit_mfrm(d,"Person",fs,"Score",anchors=anchors)
  fa <- fair_average_table(fixed,reference_plan=plan,fair_se=TRUE)
  a <- fa$reference_scores
  expect_true(all(a$Status=="fixed_by_design" & a$InferenceReason=="fixed_by_design"))
  expect_true(all(is.finite(a$Estimate) & is.na(a$Lower) & is.na(a$Upper)))
  expect_true(all(fa$raw_by_facet$Person$InferenceReason=="fixed_by_design"))
  d$Score[d$Person=="P001"] <- 4L
  j <- fit_mfrm(d,"Person",fs,"Score",method="JML",anchors=anchors[2,,drop=FALSE])
  r <- fair_average_table(j,reference_plan=plan,fair_se=TRUE)
  b <- confint(r,parm=c("P002","P001"))
  expect_identical(b$Status,c("fixed_by_design","extreme_person_score"))
  expect_identical(b$InferenceReason,b$Status)
  expect_true(all(is.na(b$Lower) & is.na(b$Upper)))
  expect_true(is.finite(b$Estimate[1]) && is.na(b$Estimate[2]))
  expect_equal(confint(unserialize(serialize(r,NULL))),r$reference_scores)
  ordinary <- subset(r$reference_scores,Person=="P003")
  expect_equal(ordinary$InferenceReason,"")
  expect_true(is.finite(ordinary$Lower))
})

test_that("reference inputs cannot silently change intervals or weights", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  f <- fit_mfrm(d,"Person",fs,"Score")
  plan <- unique(d[fs])
  for (flag in list(1, NA, "TRUE", c(TRUE,FALSE), matrix(TRUE)))
    expect_error(fair_average_table(f,reference_plan=plan,fair_se=flag),"fair_se")
  expect_error(fair_average_table(f,reference_plan=transform(plan,Weights=1)), "Weight")
  expect_error(fair_average_table(f,reference_plan=transform(plan,Weight=1i)), "Weight")
  expect_error(fair_average_table(f,reference_plan=transform(plan,Weight=rep(c(1e300,1e-300),8))), "Weight")
  expect_error(confint(fair_average_table(f,reference_plan=plan),level=matrix(.95)),"level")
})

test_that("no person interval precision leaks through summary paths after failure or pseudo-replication", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  for (f in list(suppressWarnings(fit_mfrm(d,"Person",fs,"Score",control=list(maxit=1L))),
                 suppressWarnings(fit_mfrm(rbind(d,d),"Person",fs,"Score")),
                 suppressWarnings(fit_mfrm(transform(d,w=6),"Person",fs,"Score",weight="w")))) {
    expect_false(f$readiness$ready)
    z <- suppressWarnings(fair_average_table(f,reference_plan=unique(d[fs]),fair_se=TRUE))
    expect_true(all(is.na(z$reference_scores$Lower) & nzchar(z$reference_scores$InferenceReason)))
    expect_true(all(is.na(z$raw_by_facet$Person$SE)))
    tab <- as.data.frame(f,component="person")
    expect_true(all(is.na(tab$ModelSE) & is.na(tab$PosteriorSD) & is.na(tab$WLE_SE)))
    tt <- tidy(f,"persons")
    expect_true(all(is.na(tt$std.error) & is.na(tt$interval.se)))
  }
})

test_that("person eligibility follows the same IDs from integration to decisions", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  ctl <- list(mml_integration="adaptive", quad_points=5L)
  f <- fit_mfrm(d,"Person",fs,"Score",control=ctl)
  pending <- f$person_quadrature_check$blocked
  expect_true(any(pending) && any(!pending))
  tab <- fair_average_table(f,reference_plan=unique(d[fs]),fair_se=TRUE)
  x <- tab$reference_scores
  expect_identical(x$InferenceReason=="person_quadrature_not_verified",pending)
  expect_identical(is.na(x$Estimate) & is.na(x$Lower),pending)
  expect_identical(is.na(as.data.frame(f,component="person")$PosteriorSD),pending)
  expect_identical(is.na(tidy(f,"persons")$std.error),pending)
  dec <- .tidymfrm_cut_decisions(f,2.5,by_person=TRUE)
  expect_equal(dec$ModelIntervalCount,sum(!pending))
  expect_identical(attr(dec,"person_decisions")$Decision=="Pending",pending)
  tab$reference_scores$InferenceReason <- NULL
  expect_match(.mfrm_fair_notice(tab),"Recreate")
  w <- fit_mfrm(d,"Person",fs,"Score",control=ctl,person_score="WLE")
  pt <- as.data.frame(w,component="person")
  expect_true(all(is.finite(pt$ModelSE)))
  expect_identical(is.na(pt$PosteriorSD),w$person_quadrature_check$blocked)
  bad <- fit_mfrm(d,"Person",fs,"Score",control=list(mml_integration="fixed",quad_points=5L))
  expect_true(all(plot(bad,"persons")$data$Pending))
  expect_match(.mfrm_quadrature_label(bad),"unverified")
})

test_that("pooling never consumes withheld precision, including in the deprecated interface", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  bad <- suppressWarnings(fit_mfrm(d,"Person",fs,"Score",control=list(maxit=1L),
                                   facet_shrinkage="empirical_bayes"))
  expect_true(all(is.na(bad$facets$ShrunkSE)))
  expect_warning(b <- apply_empirical_bayes_shrinkage(bad,shrink_person=TRUE),"deprecated")
  expect_true(all(is.na(b$person$ShrunkSE)))
  p <- fit_mfrm(d,"Person",fs,"Score",control=list(mml_integration="adaptive",quad_points=5L))
  ok <- !p$person_quadrature_check$blocked
  expect_warning(a <- apply_empirical_bayes_shrinkage(p,facet_prior_sd=1,shrink_person=TRUE),"deprecated")
  expect_identical(is.finite(a$person$ShrunkSE),ok)
  z <- p$person$Estimate[ok]
  w <- 1/(1+p$person$ModelSE[ok]^2)
  expect_equal(a$person$ShrunkEstimate[ok],mean(z)+w*(z-mean(z)))
  a$person$ShrunkSE[!ok] <- .001
  expect_identical(is.finite(as.data.frame(a,component="person")$ShrunkSE),ok)
})
