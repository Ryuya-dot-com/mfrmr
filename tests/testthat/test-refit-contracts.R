test_that("population extraction distinguishes fixed, estimated and inapplicable parameters", {
  d <- load_mfrmr_data("example_core")
  fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", ...)
  for (m in c("JML","JML_jeffreys","CML")) {
    x <- fit(method=m)
    for (fun in list(coef,vcov,confint,tidy))
      expect_error(fun(x,"population"),"only to MML",class="mfrm_no_population")
  }
  pd <- unique(d[c("Person","Group")])
  f <- fit(population_formula=~Group,person_data=pd)
  for (basis in c("model","sandwich")) {
    raw <- vcov(f,component="population",se_type=basis)
    expect_identical(rownames(raw),c("Pop:(Intercept)","Pop:GroupB","Pop:log_sd"))
    V <- vcov(f,component="reported_population",se_type=basis)
    b <- coef(f,type="population")
    t <- tidy(f,component="population",se_type=basis)
    ci <- confint(f,component="population",se_type=basis)
    expect_identical(names(b),rownames(V))
    expect_identical(rownames(V),colnames(V))
    expect_identical(rownames(ci),paste0("Pop:",t$term))
    expect_equal(unname(b),t$estimate)
    J <- diag(c(1,1,b[["Pop:SD"]]))
    expect_equal(unname(V),J %*% raw %*% J,tolerance=1e-10)
    expect_equal(sqrt(unname(diag(V))),t$std.error)
    expect_equal(sqrt(unname(diag(V))),t$interval.se)
    expect_equal(unname(ci[,1L]),t$conf.low)
    expect_equal(unname(ci[,2L]),t$conf.high)
  }
  expect_warning(z <- fit(population_sd=.8),class="mfrm_fixed_population_warning")
  expect_equal(coef(z,"population"),c("Pop:(Intercept)"=0,"Pop:SD"=.8))
  expect_identical(tidy(z,"population")$inference_status,rep("fixed_by_design",2L))
  expect_true(all(is.na(vcov(z,"reported_population"))))
  expect_equal(nrow(confint(z,"population")),0)
  expect_warning(h <- fit(population_sd=.8,population_formula=~Group,person_data=pd),
                 class="mfrm_fixed_population_warning")
  tab <- tidy(h,"population")
  expect_identical(tab$inference_status,c("ready","ready","fixed_by_design"))
  expect_true(is.na(tab$std.error[3L]))
  expect_true(all(is.na(vcov(h,"reported_population")["Pop:SD",])))
  expect_equal(vcov(h,"reported_population")[1:2,1:2],vcov(h,"population"))
  expect_warning(named <- fit(population_sd=.8,population_formula=~log_sd,
                              person_data=transform(pd,log_sd=seq_len(nrow(pd)))),
                 class="mfrm_fixed_population_warning")
  expect_equal(vcov(named,"reported_population")[1:2,1:2],vcov(named,"population"))
  expect_true(all(is.na(vcov(named,"reported_population")["Pop:SD",])))
})

test_that("interval selectors never truncate, negate or confuse coordinate scales", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score")
  for (kind in c("model","profile")) {
    for (id in list(1.9,0,-1,TRUE,NA_integer_,Inf,1e14,as.Date("1970-01-02"),factor("1"),matrix(1)))
      expect_error(confint(f,parm=id,se_type=kind),"parm")
    expect_error(confint(f,component="slopes",parm=1L,se_type=kind),"parm")
    expect_equal(rownames(confint(f,parm=c(2,1),se_type=kind)),c("Rater:R02","Rater:R01"))
  }
  ci <- confint(f,component="free",parm=c("Pop:log_sd","Rater:R01"),se_type="profile")
  expect_identical(rownames(ci),c("Pop:log_sd","Rater:R01"))
  expect_true(all(is.na(ci[1,])))
  expect_identical(attr(ci,"reason_code"),c("Pop:log_sd"="population_profile_unavailable"))
  expect_equal(unname(ci[2,]),unname(confint(f,parm="Rater:R01",se_type="profile")[1,]))
  expect_error(confint(f,parm="missing"),"Unknown parameter")
})

test_that("saved designs refit without looking up source data or rebuilding covariates", {
  d <- load_mfrmr_data("example_core")
  d$Weight <- 1
  d$Weight[1:4] <- 0
  d$Score[5] <- NA
  a <- data.frame(Facet="Rater",Level="R01",Value=0)
  expect_warning(f <- fit_mfrm(d,"Person",score="Score",formula=~Rater+Criterion,
                               anchors=a,weight="Weight"),"Omitted 5")
  g <- update(unserialize(serialize(f,NULL)))
  expect_identical(g$encoding$retained_rows,6:nrow(d))
  expect_identical(g$formula,f$formula)
  expect_identical(g$encoding$anchor_fixed,f$encoding$anchor_fixed)
  expect_identical(g$provenance,f$provenance)
  expect_identical(g$xi,f$xi)
  expect_identical(predict(g),predict(f))
  expect_identical(mfrm_calibration_bundle(g,"refit")$manifest,
                   mfrm_calibration_bundle(f,"refit")$manifest)

  d <- load_mfrmr_data("example_core")
  pd <- unique(d[c("Person","Group")])
  pd$A <- seq_len(nrow(pd))
  rd <- data.frame(Rater=unique(d$Rater),Tenure=seq_along(unique(d$Rater)))
  fit <- function(ctrl) fit_mfrm(d,"Person",c("Rater","Criterion"),"Score",
    population_formula=~scale(A)+Group,person_data=pd,
    facet_formulas=list(Rater=~Tenure),facet_data=list(Rater=rd),control=ctrl)
  original <- fit(list())
  ctrl <- list(maxit=500L,reltol=1e-8,quad_points=41L,mml_integration="fixed")
  reference <- fit(ctrl)
  rm(d,pd,rd,fit)
  scale <- function(...) stop("Unexpected re-evaluation of the formula")
  stored <- unserialize(serialize(original,NULL))
  expect_identical(update(stored)$provenance,original$provenance)
  cl <- update(stored,control=ctrl,evaluate=FALSE)
  rm(ctrl)
  expect_true(is.call(cl))
  refitted <- eval(cl)
  expect_identical(refitted$xi,reference$xi)
  expect_identical(refitted$provenance,reference$provenance)
  expect_identical(refitted$control,reference$control)
  expect_identical(refitted$person,reference$person)
  expect_identical(update(refitted)$xi,reference$xi)
  expect_false(identical(original$control,refitted$control))
})

test_that("refitting preserves estimators and step designs and rejects altered inputs", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  fit <- function(...) fit_mfrm(d,"Person",fs,"Score",...)
  for (f in list(fit(method="JMLE"),fit(method="CML"),fit(method="JML",jml_penalty="jeffreys"),
                 fit(model="PCM",step_formula=~Rater+Criterion))) {
    g <- update(f)
    expect_identical(g$method,f$method)
    expect_identical(g$xi,f$xi)
    expect_identical(g$provenance,f$provenance)
    expect_identical(g$steps,f$steps)
  }
  expect_error(update(fit(method="CML"),control=list(quad_points=31)),"fit_mfrm")
  expect_error(update(f,formula=~Rater),"fit_mfrm")
  expect_error(update(f,data=d),"fit_mfrm")
  expect_error(update(f,control=list(xtreme=.5)),"fit_mfrm")
  expect_error(update(f,control=list(maxit=1.5)),"maxit")
  expect_error(update(f,control=list(maxit=1,maxit=2)),"unique")
  expect_error(update(f,control=list(mml_integration=NULL)),"mml_integration")
  expect_error(update(f,evaluate=NA),"evaluate")
  batch <- mfrm_batch_fit(list(A=d),"Person",fs,"Score")
  expect_error(update(batch[[1]]),"original ratings",class="mfrm_refit_unavailable")
  old <- edited <- f
  old$refit_signature <- NULL
  expect_error(update(old),class="mfrm_refit_unavailable")
  edited$encoding$score0[1L] <- 100L
  expect_error(update(edited),class="mfrm_refit_unavailable")
  f$provenance$specification$maxit <- 1
  expect_error(update(f),class="mfrm_refit_unavailable")
})

test_that("JML uses each person's weighted range in both calibration paths", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  i <- d$Person == "P001"
  d$W <- ifelse(i,1/256,1)
  original <- d$Score
  direct <- function(x, ...) fit_mfrm(d,"Person",fs,"Score",weight="W",method="JML",xtreme=x,...)
  for (bad in list(NA,Inf,-.3,TRUE,"0.3",c(0,.3))) {
    expect_error(direct(bad),"xtreme")
    expect_error(mfrm_batch_fit(list(d),"Person",fs,"Score",method="JML",xtreme=bad),"xtreme")
  }
  for (endpoint in c(1,4)) {
    d$Score[i] <- endpoint
    # Sixteen ratings, three steps per rating, each with weight 1/256.
    expect_error(direct(3/16),"xtreme.*retained rating row")
    expect_error(direct(.3),"attainable score range")
    expect_error(direct(3/16, facet_shrinkage = "laplace"), "xtreme.*attainable")
    expect_error(direct(.3, model = "GPCM", slope_facet = "Criterion"), "xtreme.*attainable")
    expect_error(direct(.02), "tie or reverse")
    expect_error(direct(1/256), "tie or reverse")
    expect_error(direct(.002, model = "GPCM", slope_facet = "Criterion"), "free discrimination")
    f <- direct(.002)
    expect_true(is.finite(f$person$Estimate[1]))
    expect_equal(sign(f$person$Estimate[1]),sign(endpoint-2.5))
    expect_identical(update(f)$person,f$person)
    for (g in list(f, direct(.002, facet_shrinkage = "laplace"))) {
      shift <- sum(d$W[i] * abs(predict(g)[i] - endpoint))
      expect_equal(shift / .002, 1, tolerance = 1e-8,
                   info = sprintf("endpoint %d, penalty %g, shift %.16g", endpoint, g$control$facet_l2_pen, shift))
    }
    anchors <- data.frame(Facet="Person",Level=c("P001","P002"),Anchor=c(0,1))
    expect_identical(direct(.3,anchors=anchors)$person$Estimate[1],0)
  }
  batch <- function(record) mfrm_batch_fit(d,"Person",fs,"Score",method="JML",xtreme=.3,
    weight="W",score_matrix=cbind(regular=original,extreme=d$Score),return_fits=FALSE,
    on_error=record,threads=2L)
  for (policy in c("record","stop")) {
    expect_warning(out <- batch(policy),"xtreme")
    expect_identical(out$FailedStage,c(NA_character_,"estimation"))
    expect_identical(attr(out,"errors")$ReplicateID,"extreme")
    expect_true(is.finite(out$LogLik[1]))
    expect_false(out$InferenceReady[2])
  }
  tab <- as.data.frame(f,component="slopes")
  expect_s3_class(tab,"data.frame")
  expect_equal(nrow(tab),0L)
  expect_true(all(c("Facet","Level","Estimate","ModelSE") %in% names(tab)))
})

test_that("penalized JML resolves both weighted endpoints before reporting fit", {
  d <- load_mfrmr_data("example_core")
  d <- d[order(seq_len(nrow(d)) %% 7L), ]
  low <- d$Person == "P002"
  high <- d$Person == "P001"
  d$Score[low] <- 1
  d$Score[high] <- 4
  d$W <- ifelse(low | high, 1/256, 1)
  for (target in c(.002, 1e-17)) {
    f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML",
                  weight = "W", xtreme = target, facet_shrinkage = "laplace")
    expect_true(f$converged)
    p <- predict(f, type = "probs")
    # Distance from the top category stays measurable even if the mean rounds to 4.
    expect_equal(sum(d$W[low] * (p[low, ] %*% 0:3)) / target, 1, tolerance = 1e-8)
    expect_equal(sum(d$W[high] * (p[high, ] %*% 3:0)) / target, 1, tolerance = 1e-8)
    loglik <- sum(d$W * log(p[cbind(seq_len(nrow(d)), d$Score)]))
    expect_equal(f$loglik, loglik, tolerance = 1e-11)
    if (target == .002) {
      v <- rowSums(p * outer(drop(p %*% 1:4), 1:4, "-")^2)
      se <- 1 / sqrt(tapply(d$W * v, d$Person, sum))
      expect_equal(f$person$ConditionalSE, as.numeric(se[f$person$Person]), tolerance = 1e-8)
    }
  }
})
