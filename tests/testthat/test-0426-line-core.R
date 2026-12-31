test_that("linked ratings keep the rubric, scorer and decision through reuse", {
  d <- load_mfrmr_data("example_core")
  names(d)[match(c("Rater","Criterion"), names(d))] <- c("Teacher","RaterTask")
  facets <- c("Teacher","RaterTask")
  for (rule in c("none", "lower", "higher")) {
    rubric <- list(construct="Accent", low_label="None", high_label="Strong", decision=rule)
    if (rule=="none") {
      f <- fit_mfrm(d, "Person", facets, "Score", rating_levels=1:4,
                    direction=rubric, rating_records=list(rater="Teacher"))
    } else {
      f <- fit_mfrm(d, "Person", facets, "Score", rating_min=1, rating_max=4,
                    direction=rubric, rating_records=list(rater="Teacher"))
    }
    link <- function(...) anchor_to_baseline(d, f, "Person", facets, "Score", "Teacher", ...)$fit
    a <- unserialize(serialize(link(), NULL))
    expect_identical(a$direction, rubric)
    expect_identical(summary(a)$category_use$Rater, sort(unique(as.character(d$Teacher))))
    expect_identical(update(a)$direction, rubric)
    expect_identical(link(direction=NULL)$direction, rubric)
    expect_error(link(direction=modifyList(rubric,list(decision=if(rule=="lower") "higher" else "lower"))),
                 "original direction")
    if (rule=="lower") expect_error(link(rating_min=0), "original rating bounds")
    b <- mfrm_calibration_bundle(a, "linked")
    expect_identical(b$direction, rubric)
    cuts <- list(logit=0)
    if (rule=="none") {
      expect_error(score_mfrm_bundle(b,d,cut_scores=cuts),"none")
      expect_error(classification_table(a),"higher-is-passing")
    } else {
      s <- score_mfrm_bundle(b,d,cut_scores=cuts)$scores
      expect_equal(s$Category, 1L + if (rule=="lower") (s$Estimate>0) else (s$Estimate>=0))
    }
    a$direction <- NULL
    expect_error(mfrm_calibration_bundle(a, "damaged"), "direction")
    expect_error(update(a), "direction")
  }
})

test_that("a held calibration never retains covariate tests in a saved summary", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  fit <- function(x, ...) fit_mfrm(x,"Person",fs,"Score", facet_formulas=list(Rater=~x),
    facet_data=list(Rater=data.frame(Rater=sprintf("R%02d",1:4),x=1:4)), ...)
  good <- fit(d)
  expect_true(is.finite(summary(good)$explanatory$pValue))
  expect_warning(dup <- fit(rbind(d,d[1,])), "Repeated")
  for(f in list(dup,fit(d,control=list(maxit=1L)),fit(d,rating_records=list(dependence="halo")))) {
    expect_true(is.finite(f$explanatory$Estimate))
    expect_true(all(is.na(f$explanatory[c("z","pValue")])))
    f$explanatory <- good$explanatory
    expect_true(all(is.na(summary(f)$explanatory[c("ModelSE","SandwichSE","z","pValue")])))
    expect_true(is.na(tidy(f,"explanatory")$std.error))
  }
  w <- mfrm_workflow(d, "Person",fs,"Score",fit=f)
  expect_true(is.na(summary(w)$explanatory$pValue))
})

test_that("input and response keys preserve the original identities", {
  d <- expand.grid(ID=LETTERS[1:8],Rater=c("X","Y"))
  d$Person <- c(0,1,2,0,1,2,1,0, 0,2,1,2,1,0,1,0)
  z <- describe_mfrm_data(d,"ID","Rater","Person")
  expect_equal(z$overview$Persons,8)
  expect_false(z$duplicate_cell_summary$HasDuplicates)
  d$Response <- 1e15+as.integer(d$Rater)
  graph <- function(d) check_mfrm_connectivity(d,"ID","Rater","Person",response_id="Response")
  expect_error(graph(d), "Unsafe numeric ID")
  d$Response <- sprintf("%.0f",d$Response)
  expect_equal(sum(summary(graph(d),unit="response")$shared$Shared),0)
  expect_equal(sum(summary(graph(d),unit="person")$shared$Shared),8)
  x <- expand.grid(Person=letters[1:4],A=1:2,B__C=1:2,A__B=1:2,C=1:2)
  x$Score <- seq_len(nrow(x))%%3
  tabs <- describe_mfrm_data(x,"Person",names(x)[2:5],"Score")$facet_crosstabs
  expect_length(tabs,6L)
  expect_length(unique(vapply(tabs, function(z) paste(z$FacetA[1],z$FacetB[1]),"")),6L)
})

test_that("the calibration formula preserves literal names including interactions", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater ID","Task-2")
  names(d)[match(c("Rater","Criterion"), names(d))] <- facets
  f <- fit_mfrm(d,"Person",facets,"Score",facet_interactions=list(facets))
  expect_identical(all.vars(formula(f)),facets)
  expect_identical(formula(f)[[2L]][[3L]],quote(`Rater ID`:`Task-2`))
})

test_that("a fixed dummy cannot create a free direction of separation", {
  d <- load_mfrmr_data("example_core")
  p <- unique(d[c("Person","Group")])
  d$Extra <- "ordinary"
  d$Extra[which(d$Score==4)[1L]] <- "one"
  fit <- function(key=NULL, fixed=key) fit_mfrm(d,"Person",c("Rater","Criterion",key),
     "Score",population_formula=~Group,person_data=p,dummy_facets=fixed)
  expect_equal(as.numeric(logLik(fit("Extra"))),as.numeric(logLik(fit())),tolerance=1e-9)
  expect_error(fit("Extra",NULL),"No finite maximum-likelihood")
})

test_that("three-group pairwise Wald tests are distinguished from omnibus LRTs", {
  d <- load_mfrmr_data("example_core")
  d$Grp <- LETTERS[as.integer(factor(d$Person))%%3+1]
  f <- fit_mfrm(d,"Person",c("Rater","Criterion"),"Score",rating_min=1,rating_max=4)
  for (method in c("mml_lrt","cml_lrt","logistic")) {
    x <- analyze_dff(f,facet="Rater",group="Grp",method=method)
    z <- x$pairwise
    expect_true(all(grepl("Wald z",z$Method)))
    expect_true(all(grepl("LRT",x$omnibus$Method)))
    expect_equal(z$pValue,2*pnorm(-abs(z$Contrast/z$SE)))
  }
})
