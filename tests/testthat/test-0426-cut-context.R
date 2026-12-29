test_that("a point decision, a model screen and a plotted ability interval answer three questions", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_analysis(d, "Person", c("Rater","Criterion"), "Score", cut_scores=list(fair=2.5))
  a <- summary(wf)$decisions
  p <- plot(wf, "persons", draw=FALSE)
  z <- attr(p, "person_decisions")
  expect_identical(a$PersonIntervalStatus, "review")
  expect_equal(a$CutLogit, -.01565273, tolerance=1e-6)
  expect_equal(c(a$PassCount, a$PendingCount, a$Available_ModelSE, a$Borderline90_ModelSE),
               c(26, 0, 48, 15))
  expect_equal(sum(z$Borderline90_ModelSE), 15)
  expect_equal(sum(p$data$Low <= a$CutLogit & p$data$High >= a$CutLogit), 19)
  expect_match(p$data$DecisionSummary[1], "15/48 near cut")
  expect_equal(z$ModelScreenValue[z$Person=="P001"], .98024474, tolerance=1e-7)
  expect_identical(z$Decision[z$Person=="P039"], "Pass")
  expect_true(p$data$Estimate[p$data$Person=="P039"] < 0)
  expect_equal(sum(p$data$Estimate>=0),25)
  expect_true(all(z$CutLogit == a$CutLogit & z$ProbabilityBasis == "conditional_posterior"))
  expect_identical(z, attr(plot(wf,"persons",level=.8,draw=FALSE),"person_decisions"))
  expect_match(render_mfrm_report(wf, include_rater_cards=FALSE), "conditional posterior probability")
  j <- fit_mfrm(d,"Person",c("Rater","Criterion"),"Score",method="JML")
  profile <- attr(plot(j,"persons",cut_scores=list(fair=2.5)), "person_decisions")
  expect_true(all(profile$ProbabilityBasis=="profile_likelihood_ratio"))
  # The companion retains a compact record review when no plan was supplied.
  companion <- mfrm_analysis(d,"Person",c("Rater","Criterion"),"Score",testlet="Rater")$testlet
  plan <- unique(d[d$Rater %in% c("R01","R02"),c("Rater","Criterion")])
  tab <- classification_table(companion,plan,list(logit=0),list(category_sum=12),theta=0)$table
  expect_true(all(tab$ProjectionBasis=="testlet_plan_only" & tab$SourceRecordStatus=="review"))
})

test_that("whole-workflow holds and conditional projections remain distinguishable after reload", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater","Criterion")
  workflow <- function(records) mfrm_analysis(d, "Person",fs,"Score",cut_scores=list(fair=2.5),
    measure=list(rating_records=records))
  ok <- workflow(list(plan=d[c("Person",fs)], dependence="independent", sharing="random", missing="none"))
  h <- unserialize(serialize(workflow(list(dependence="halo")),NULL))
  a <- summary(ok)$decisions
  b <- summary(h)$decisions
  expect_identical(a$PersonIntervalStatus, "conditional")
  expect_true(all(tidy(ok,"persons")$inference_status=="ready"))
  expect_identical(a$InferenceStatus,"ready")
  expect_identical(b$CalibrationStatus,"ready")
  expect_identical(b$PersonIntervalStatus,"withheld")
  expect_equal(c(b$PassCount,b$PendingCount,b$ModelIntervalCount),c(26,0,0))
  expect_true(is.na(b$Borderline90_ModelSE))
  expect_match(b$PersonIntervalReason,"local_dependence")
  expect_true(all(tidy(h,"persons")$person_interval_status=="withheld"))
  panel <- plot(h,"persons",draw=FALSE)
  expect_equal(attr(panel,"cut_table"), as.data.frame(b))
  screen <- attr(panel,"person_decisions")
  expect_true(all(is.na(screen$ModelScreenValue) & is.na(screen$Borderline90_ModelSE)))
  expect_match(render_mfrm_report(h,include_rater_cards=FALSE),"Person intervals withheld")
  plan <- unique(d[d$Rater %in% c("R01","R02"),fs])
  classify <- function(w) classification_table(w$fit,plan,cut_scores=list(logit=0),
      score_cuts=list(category_sum=12),theta=c(-1,1),theta_weights=c(1,1))
  x <- classify(h)
  y <- classify(ok)
  expect_equal(x$table$Accuracy, y$table$Accuracy)
  expect_true(all(x$table$ForecastFor == "at_theta" & x$table$RatingsPerPerson == 8))
  expect_true(all(x$marginal$ForecastFor == "weighted_population"))
  expect_true(all(x$eap_normal$marginal$ForecastFor == "weighted_population"))
  pair <- classification_table(ok$fit, plan[plan$Rater == "R01", ],
    additional_plan = plan[plan$Rater == "R02", ], theta = c(-1, 1), theta_weights = c(1, 1))
  expect_true(all(pair$additional$by_score$ForecastFor == "given_initial_score"))
  expect_true(all(pair$additional$marginal$RatingsPerPerson == 4 &
                  pair$additional$marginal$CombinedRatingsPerPerson == 8))
  expect_equal(x$table$Accuracy[x$table$Theta==-1 & x$table$Method=="lee_sum"],.9373038,tolerance=1e-6)
  for (v in list(x$table,x$marginal,x$classification_matrix,x$eap_normal$table,
                 x$eap_normal$marginal,x$eap_normal$decisions)) {
    expect_true(nrow(v)>0 && all(v$ProjectionBasis=="independent_plan_only" &
      v$SourceRecordStatus=="withheld" & v$SourceRecordHold=="local_dependence"))
  }
  expect_true(all(y$table$SourceRecordStatus=="conditional" & !nzchar(y$table$SourceRecordHold)))
  info <- function(k) compute_information(h$fit,theta_points=3L, by="Rater",
      rating_plan=data.frame(Rater="R01",Criterion="Content",Count=k))
  four <- info(4)
  expect_equal(four$test_information$SE,info(1)$test_information$SE/2)
  expect_true(all(four$level_information$SourceRecordHold=="local_dependence"))
  expect_match(plot(four)$labels$caption,"local_dependence")
  cmp <- mfrm_plan_comparison(h$fit)$comparison
  expect_true(all(cmp$SourceRecordHold=="local_dependence" & is.finite(cmp$LatentSE) & is.na(cmp$Phi)))
})
