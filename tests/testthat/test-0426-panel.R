# Of 60 matched pairs, 24 favour A, 12 favour B and 24 are extreme.
paired_panel <- function() data.frame(Person = rep(1:60, 2), Rater = rep(c("A","B"), each = 60),
    Score = rep(c(1,0,1,0,1,0,1), c(24,24,12,24,12,12,12)))

test_that("panel length counts ratings, anchors and informative persons separately", {
  d <- transform(paired_panel(), wt = 2)
  run <- function(data, ...) fit_mfrm(data, "Person", "Rater", "Score",
      method = "JML", weight = "wt", rating_min = 0, rating_max = 1, ...)
  extra <- rbind(transform(d[1,], Person = 61, wt = 0),
                 transform(d[2,], Person = 62, Score = NA_real_))
  expect_warning(f <- run(rbind(d, extra)), "Omitted 2 rating")
  s <- summary(f)
  expect_equal(s$panel_size, data.frame(Ratings=2L, Persons=60L, FixedPersons=0L,
    UnanchoredPersons=60L, OrdinaryJMLPersons=36L))
  expect_equal(with(s$panel_size, sum(Ratings * OrdinaryJMLPersons)), s$overview$CalibrationRows)
  expect_match(s$inference_scope, "36 of these persons")
  expect_match(s$inference_scope, "same weights and anchors")
  a <- data.frame(Facet = "Person", Level = as.character(1:60), Anchor = 0)
  mixed <- summary(run(d, anchors = a[c(1,37),]))
  expect_equal(mixed$panel_size$UnanchoredPersons, 58L)
  expect_equal(mixed$panel_size$OrdinaryJMLPersons, 37L)
  expect_match(mixed$inference_scope, "35 of these persons")
  fixed <- summary(run(d, anchors = a))
  expect_equal(fixed$panel_size$FixedPersons, 60L)
  expect_equal(fixed$panel_size$OrdinaryJMLPersons, 60L)
  expect_false(grepl("Short panels", fixed$inference_scope))
  expect_match(fixed$person_intervals$scope, "All abilities are fixed")
  f$encoding$person0 <- NULL
  expect_null(.mfrm_panel_size(f))
  expect_match(.mfrm_jml_panel_note(f), "unavailable")
})

test_that("available JML contrasts retain the caution through a tolerance change", {
  d <- paired_panel()
  # Negative association in these pairs puts MML at a variance boundary.
  held <- suppressWarnings(fit_mfrm(d, "Person", "Rater", "Score", method="MML",
                           rating_min=0, rating_max=1))
  expect_false(held$readiness$ready)
  expect_false(grepl("JML facet", mfrm_contrasts(held,list(D=c(B=1,A=-1)),"Rater")$estimates$Note))
  # Retain the same ratio of discordant pairs in a positive-association control.
  d$Score <- rep(c(1,0,1,0,1,0,1), c(16,26,18,16,8,18,18))
  run <- function(method, ...) fit_mfrm(d, "Person", "Rater", "Score", method = method,
    rating_min = 0, rating_max = 1, ...)
  for (m in c("JML","JML_jeffreys","CML","MML")) {
    f <- run(m)
    ct <- mfrm_contrasts(f, list(B_A=c(B=1,A=-1)), "Rater")
    expect_identical(ct$panel_size, summary(f)$panel_size)
    expect_equal(ct$estimates$Status,"provided")
    if (m %in% c("JML","CML"))
      expect_equal(ct$estimates$Estimate, log(16/8) * if (m=="JML") 2 else 1, tolerance = 1e-6)
    expect_identical(grepl("EAP intervals", f$person_intervals$scope), m=="MML")
    if (m!="JML") expect_null(ct$panel_size$OrdinaryJMLPersons)
    if (m %in% c("JML","JML_jeffreys")) {
      phrase <- if (m=="JML") "Adding more people" else "too narrow"
      expect_match(ct$estimates$Note, phrase)
      expect_match(ct$panel_note, "no free steps")
      expect_match(summary(f)$inference_scope, phrase)
      saved <- unserialize(serialize(ct,NULL))
      expect_identical(summary(saved), ct$estimates)
      rechecked <- summary(saved, tolerance=.4)
      expect_true(endsWith(rechecked$Note,ct$estimates$Note))
      expect_identical(rechecked, mfrm_contrasts(f,list(B_A=c(B=1,A=-1)), "Rater", tolerance=.4)$estimates)
      f$person_intervals$scope <- "EAP intervals can miss"
      expect_false(grepl("EAP intervals",summary(f)$person_intervals$scope))
    } else expect_null(ct$panel_note)
  }
  expect_false(grepl("EAP intervals", run("MML",person_score="WLE")$person_intervals$scope))
})

test_that("uneven panels and their limits reach workflow and individual reports", {
  d <- load_mfrmr_data("example_core")
  ix <- match(d$Person,unique(d$Person))
  d <- d[ix>24 | d$Rater=="R01",]
  w <- mfrm_analysis(d,"Person",c("Rater","Criterion"),"Score",method="JML_jeffreys",
                     rating_min=1,rating_max=4)
  workflow_summary <- summary(w)
  tab <- workflow_summary$panel_size
  expect_equal(tab$Ratings, sort(unique(as.integer(table(d$Person)))))
  expect_equal(sum(tab$Ratings*tab$Persons),nrow(d))
  expect_identical(tab, summary(w$fit)$panel_size)
  expect_match(workflow_summary$inference_scope, paste0(": ",stats::median(as.numeric(table(d$Person)))," retained"))
  panel_report <- render_mfrm_report(w,include_rater_cards=FALSE)
  expect_match(panel_report, "Retained ratings per person")
  rater_report <- render_mfrm_report(w,rater="R01",criterion_facet="Criterion")
  expect_match(rater_report, "too narrow")
})

test_that("variable slopes and missing panel metadata do not imply ordinary CML support", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d,"Person",c("Rater","Criterion"),"Score",rating_min=1,rating_max=4,
      method="JML",model="GMFRM",slope_facet="Rater",step_facet="Common",xtreme=0)
  slope_summary <- summary(f)
  expect_null(slope_summary$panel_size$OrdinaryJMLPersons)
  expect_match(slope_summary$inference_scope, "With varying slopes")
  expect_false(grepl("Compare CML",slope_summary$inference_scope))
  f$xi_layout$step_len <- NULL
  expect_match(.mfrm_jml_panel_note(f),"step status unknown")
  f$encoding$person0 <- f$encoding$person0[-1]
  expect_null(.mfrm_panel_size(f))
})
