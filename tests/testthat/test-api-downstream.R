test_that("ambiguous contrasts require the target at every public entry", {
  x <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  x[fs] <- lapply(x[fs], function(y) as.character(match(y, sort(unique(y)))))
  gap <- list(gap = c("1" = 1, "2" = -1))
  expect_warning(f <- fit_mfrm(x,"Person",fs,"Score",population_sd = 1), "fixed")
  w <- mfrm_workflow(x,"Person",fs,"Score",fit = f)
  b <- fit_mfrm_testlet(x, testlet="Rater", facets=fs, fixed_population_mean=0,
                         fixed_person_variance=1, fixed_testlet_variance=.4)
  expect_error(mfrm_contrasts(f,gap), "Rater.*Criterion", class="mfrm_ambiguous_contrast")
  for (obj in list(w, f, b)) expect_error(summary(obj,facet_contrasts=gap), "contrast_facet")
  expect_error(compare_mfrm(f,b,facet_contrasts=gap), "contrast_facet")
  expect_error(render_mfrm_report(w,facet_contrasts=gap), "contrast_facet")
  expect_error(export_facets_tables(f,criterion_contrasts=gap), "criterion_facet")
  for (target in fs) {
    a <- summary(mfrm_contrasts(f,gap,facet=target))
    tab <- summary(w,facet_contrasts=gap,contrast_facet=target)$report_tables[["Main facet contrasts"]]
    expect_equal(a$Estimate,tab$Estimate)
    expect_identical(a$Facet,target)
    expect_identical(compare_mfrm(f,b,facet_contrasts=gap,contrast_facet=target)$contrasts$Facet,target)
    if (requireNamespace("openxlsx", quietly=TRUE)) {
      path <- export_facets_tables(f,criterion_contrasts=gap,criterion_facet=target)
      wb <- openxlsx::read.xlsx(path,sheet="Main facet contrasts",startRow=2)
      expect_equal(wb$Estimate,a$Estimate)
      expect_equal(wb$SE,a$SE)
    }
  }
})

test_that("predictions isolate missing covariates and preserve regression uncertainty", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  pd <- unique(d[c("Person","Group")])
  Group <- c("A","B","B","B")
  z <- fit_mfrm(d,"Person",fs,"Score",population_formula=~Group,person_data=pd)
  z <- unserialize(serialize(z,NULL))
  nd <- data.frame(Person=c("P001","X","Y","Y","Z"),Rater="R01",Criterion="Content")
  cov <- data.frame(Person=c("X","Y","Z"),Group=c("A","B","B"))
  ok <- nd$Person!="Y"
  for (type in c("link","response","probs")) {
    get_pred <- function(rows, p) predict(z, nd[rows, ], type=type, person_data=p, se.fit=type!="probs")
    expect_warning(out <- get_pred(TRUE, transform(cov,Group=c("A","unknown","B"))), "Y")
    ref <- get_pred(ok, cov)
    if (type=="probs") {
      expect_true(all(is.na(out[!ok,])))
      expect_equal(out[ok,],ref)
    } else for (nm in c("fit","se.fit")) {
      expect_true(all(is.na(out[[nm]][!ok])))
      expect_equal(out[[nm]][ok],ref[[nm]])
    }
  }
  expect_warning(held <- predict(z,nd,person_data=cov["Person"]), "Group")
  expect_true(is.finite(held[1]) && all(is.na(held[-1])))
  expect_warning(held <- predict(z,nd), "X", class="mfrm_missing_covariates")
  expect_identical(which(is.na(held)),2:5)
  expect_error(simulate(z,newdata=nd[-1,],ability="population",person_data=cov["Person"]), "Group")
  ref <- predict(z,nd,population_reference=data.frame(Group="A"),se.fit=TRUE)
  expect_equal(ref,predict(z,nd,person_data=transform(cov,Group="A"),se.fit=TRUE))
  expect_gt(ref$se.fit[2],predict(z,nd[2,],theta=unname(z$population$coefficients[1]),se.fit=TRUE)$se.fit)
  expect_error(predict(z,nd,theta=0,population_reference=data.frame(Group="A")), "population_reference")
  expect_error(predict(z,nd[2:3,],theta=c(Y=1,X=-1)), "theta")
  expect_error(predict(z,nd,se.fit=1),"se.fit")
  a <- fit_mfrm(d,"Person",fs,"Score",population_formula=~A,person_data=transform(pd,A=as.integer(Group=="B")))
  expect_warning(v <- predict(a,nd,person_data=transform(cov,A=c(0,1,Inf)),se.fit=TRUE),"Z")
  expect_true(is.na(v$fit[5]) && is.na(v$se.fit[5]) && all(is.finite(v$fit[1:4])))
  Tenure <- 4
  fr <- fit_mfrm(d,"Person",fs,"Score",facet_formulas=list(Rater=~Tenure),
                 facet_data=data.frame(Rater=sort(unique(d$Rater)),Tenure=1:4))
  expect_error(predict(fr,data.frame(Rater="New",Criterion="Content",theta=0),
                       facet_data=data.frame(Rater="New")), "Tenure")
})

test_that("refitting refreshes assignment, panels and comparison denominators", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  d$Weight <- as.integer(!(d$Rater=="R01" & as.integer(sub("P","",d$Person))<=12))
  build <- function(f=NULL) mfrm_workflow(d,"Person",fs,"Score",fit=f,
    rater_panels=c(R01="West",R02="West",R03="East",R04="East"),
    expected_design=d[c("Person",fs)])
  expect_warning(f <- fit_mfrm(d,"Person",fs,"Score",weight="Weight"), "Omitted 48")
  old <- build(f)
  expect_warning(refit <- step_mfrm_measure(old), "Weight")
  refit <- unserialize(serialize(refit,NULL))
  fresh <- step_mfrm_measure(build())
  expect_equal(nobs(refit$fit),768)
  expect_identical(refit$connectivity$rater_linkage,fresh$connectivity$rater_linkage)
  expect_identical(refit$planned_coverage,fresh$planned_coverage)
  expect_equal(refit$planned_coverage$MissingExpectedCells,0)
  expect_match(render_mfrm_report(step_mfrm_gtheory(old)), "720.*768|768.*720")
  legacy <- refit
  legacy$spec[c("rater_panels","expected_design")] <- NULL
  legacy$connectivity$rater_linkage <- old$connectivity$rater_linkage
  legacy$planned_coverage <- old$planned_coverage
  expect_warning(repaired <- summary(legacy), "roster")
  expect_null(repaired$planned_coverage)
  expect_equal(sum(repaired$connectivity$rater_linkage$components$Edges),192)
  expect_warning(dup <- fit_mfrm(rbind(d,d[1,]),"Person",fs,"Score"),"Repeated")
  expect_identical(attr(vcov(dup),"inference_reasons"),"repeated_rating_cells_require_review")
  expect_identical(attr(vcov(dup,facet="Rater"),"inference_reasons"),"repeated_rating_cells_require_review")
  expect_error(augment(old,newdata=d[1:3,]),"newdata")
  expect_error(vcov(f,component="design",facet="Rater"), "facet")
  pd <- unique(d[c("Person","Group")])
  m <- step_mfrm_measure(build(),method="JML",compare_methods=c("M","JMLE","MML"),
                         population_formula=~Group,person_data=pd)
  expect_identical(m$method_comparison$Method,c("JML","MML"))
  expect_identical(m$method_comparison$PopulationFormula,c(NA_character_,"~Group"))
  expect_equal(m$method_comparison$PersonsCompared,c(48,48))
  r <- step_mfrm_measure(build(),method="MML",population_formula=~Group,person_data=pd)
  expect_equal(m$method_comparison$PersonMAD[2],median(abs(r$fit$person$Estimate-m$fit$person$Estimate)))
  expect_equal(anova(fresh,r,nested=FALSE)$table$AIC,anova(fresh$fit,r$fit,nested=FALSE)$table$AIC)
})
