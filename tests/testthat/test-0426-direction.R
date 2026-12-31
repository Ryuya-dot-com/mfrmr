speech_direction <- function(rule = "none") {
  list(construct = "Perceived accentedness", low_label = "No perceived accent",
       high_label = "Strong perceived accent", decision = rule)
}

speech_ratings <- function() {
  set.seed(426)
  d <- expand.grid(Speaker = 1:100, Rater = LETTERS[1:3], Task = 1:3,
                   stringsAsFactors = FALSE)
  z <- rnorm(100)[d$Speaker] + rnorm(nrow(d), sd = 1.4)
  d$Accent <- pmax(2, pmin(8, round(5 + z))) + c(A = 0, B = -1, C = 1)[d$Rater]
  d
}

test_that("a shared scale distinguishes permitted grades from observed ones throughout", {
  d <- speech_ratings()
  args <- list(data = d, person = "Speaker", facets = c("Rater", "Task"),
               score = "Accent", rating_min = 1, rating_max = 9, direction = speech_direction())
  desc <- do.call(describe_mfrm_data, args)
  w <- do.call(mfrm_analysis, args)
  expect_true(w$fit$readiness$ready)
  expect_null(w$diagnostics$decisions)
  s <- summary(w)
  u <- s$category_use
  expect_equal(u$Rater, LETTERS[1:3])
  expect_identical(u$Unused, c("1, 9", "8, 9", "1, 2"))
  expect_equal(u$Ratings, rep(300, 3))
  expect_true(all(u$Steps == "Identified" & u$Permitted == 9 & u$Used == 7))
  expect_equal(u[1:8], summary(desc)$category_use[1:8])
  expect_equal(u, summary(w$fit)$category_use)
  expect_equal(u$Observed, c("2 to 8", "1 to 7", "3 to 9"))
  expect_true(all(w$fit$steps$Identified))
  detail <- tidy(w, "category_use")
  expect_equal(detail$Count, as.integer(t(table(d$Rater, d$Accent))))
  expect_identical(as.data.frame(detail), as.data.frame(w, component = "category_use"))
  expect_equal(sum(detail$Status == "Unused"), 6)
  expect_equal(sum(w$diagnostics$category_counts$Status == "Unused"), 6)
  expect_true(all(tidy(w,"persons")$higher_toward == speech_direction()$high_label))
  expect_true(all(tidy(w,"raters")$higher_toward == speech_direction()$low_label))
  expect_match(s$methods_specification, "No perceived accent")
  expect_false(grepl("higher ability", s$methods_specification, fixed = TRUE))
  expect_error(step_mfrm_diagnose(w, cut_scores = list(fair = 5)), "decision")
  expect_error(classification_table(w$fit), "higher-is-passing")
  for (type in c("persons","raters","category_use","wright","steps")) {
    p <- plot(w, type = type, draw = FALSE)
    expect_match(p$labels$caption, "9 = Strong perceived accent", fixed = TRUE)
  }
  grid <- plot(w$fit, type = "category_use")$data
  expect_equal(grid$Label, as.character(detail$Count))
  expect_equal(sum(grid$Label == "0"), 6)
  tmp <- tempfile()
  on.exit(unlink(tmp))
  saveRDS(w, tmp)
  reopened <- readRDS(tmp)
  reopened_summary <- summary(reopened)
  expect_equal(reopened_summary$category_use, u)
  expect_identical(reopened_summary$direction_note, s$direction_note)
  expect_identical(update(w$fit)$direction, w$fit$direction)
  incomplete <- w$fit
  incomplete$encoding$score0 <- NULL
  expect_no_warning(archived <- summary(incomplete))
  expect_null(archived$category_use)
  expect_error(plot(incomplete, type = "category_use"), "Retained scores are unavailable")
  for (report in list(render_mfrm_report(reopened), render_mfrm_report(reopened, rater = "B"))) {
    expect_match(report, "1 = No perceived accent")
    expect_match(report, "No pass/fail rule")
    expect_match(report, "Category use by rater")
    expect_match(report, "8, 9")
  }
  msgs <- character()
  pcm <- withCallingHandlers(do.call(fit_mfrm, c(args, list(model = "PCM", step_facet = "Rater"))),
    warning = function(w) {
      msgs <<- c(msgs, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
  expect_equal(sum(grepl("No finite structural", msgs)), 1)
  expect_true("unobserved_step_category" %in% pcm$readiness$reason_codes)
  expect_true(all(pcm$steps$Supported & !pcm$steps$Identified & is.na(pcm$steps$Estimate)))
  expect_true(all(summary(pcm)$category_use$Steps == "Review"))
  expect_identical(plot(pcm, type = "category_use")$data$Count, grid$Count)
})

test_that("lower and higher Fair rules are inclusive and align with the screening tail", {
  d <- load_mfrmr_data("example_core")
  run <- function(rule, method = "MML") {
    w <- mfrm_workflow(d, "Person", c("Rater","Criterion"), "Score",
      rating_min = 1, rating_max = 4, direction = speech_direction(rule))
    step_mfrm_diagnose(step_mfrm_measure(w, method = method), cut_scores = list(fair = 2.5))
  }
  for (method in c("MML","JML")) {
    hi <- run("higher", method)
    lo <- run("lower", method)
    a <- attr(plot(hi,"persons",draw=FALSE), "person_decisions")
    b <- attr(plot(lo,"persons",draw=FALSE), "person_decisions")
    expect_identical(hi$fit$person$Estimate, lo$fit$person$Estimate)
    expect_identical(a$Person,b$Person)
    expect_equal(a$ModelScreenValue, 1 - b$ModelScreenValue, tolerance = 1e-10)
    expect_equal(b$Decision == "Pass", lo$fit$person$FairM <= 2.5)
    lower_decisions <- summary(lo)$decisions
    expect_identical(lower_decisions$DecisionRule, "Fair(M) <= CutFairM")
    expect_equal(lower_decisions$PassCount, sum(b$Decision == "Pass"))
    expect_equal(lower_decisions$ClearPass_Model, summary(hi)$decisions$ClearFail_Model)
    lower_curve <- plot(lo, "cut_sensitivity", draw = FALSE)
    expect_match(lower_curve$labels$caption, "at or below")
  }
  scores <- c(1, 1.5, 1.5 + .Machine$double.eps, 2)
  expect_identical(mfrmr:::.mfrm_cut_pass(scores, 1.5, lower = TRUE), c(TRUE, TRUE, NA, FALSE))
  expect_identical(mfrmr:::.mfrm_point_category(scores, 1.5, lower = TRUE), c(1L, 1L, NA_integer_, 2L))
})

test_that("metadata follows the explicit rater and cannot invent rubric endpoints", {
  d <- load_mfrmr_data("example_core")
  names(d)[match(c("Rater","Criterion"), names(d))] <- c("Teacher","RaterTask")
  fs <- c("Teacher", "RaterTask")
  dr <- speech_direction()
  rec <- list(rater = "Teacher")
  expect_error(fit_mfrm(d,"Person",fs,"Score",direction=dr), "Declare both")
  bad <- dr
  bad$decision <- "high"
  expect_error(fit_mfrm(d,"Person",fs,"Score",rating_levels=1:4,direction=bad), "decision")
  bad <- dr
  bad$low_label <- bad$high_label
  expect_error(fit_mfrm(d,"Person",fs,"Score",rating_levels=1:4,direction=bad), "distinct")
  f <- fit_mfrm(d,"Person",fs,"Score",rating_min=1,rating_max=4,
                positive_facets="Teacher", direction=dr, rating_records=rec)
  expect_equal(summary(f)$category_use$Rater, sort(unique(as.character(d$Teacher))))
  expect_match(summary(f)$direction_note[3], "higher ratings")
  w <- mfrm_workflow(d,"Person",fs,"Score",fit=f)
  expect_identical(w$spec$rater_facet,"Teacher")
  expect_identical(summary(w)$direction_note,summary(f)$direction_note)
  expect_error(mfrm_workflow(d,"Person",fs,"Score",fit=f,rater_facet="RaterTask"), "must agree")
  desc <- describe_mfrm_data(d,"Person",fs,"Score",rating_records=rec)
  expect_identical(desc$agreement$settings$rater_facet,"Teacher")
  small <- transform(d, Score=pmin(3, Score))
  partial <- fit_mfrm(small,"Person",fs,"Score")
  expect_error(mfrm_workflow(small,"Person",fs,"Score",fit=partial,direction=dr), "declared rubric")
  d$Score <- ifelse(d$Score >= 3, d$Score + 1, d$Score)
  comp <- suppressWarnings(describe_mfrm_data(d,"Person",fs,"Score",rating_records=rec,
    direction=dr,category_policy="collapse",rating_min=1,rating_max=5))
  expect_true(all(comp$category_use$Allowed == "1 to 5"))
  expect_match(comp$direction_note[1], "5 = Strong perceived accent")
  expect_true(all(grepl("3", comp$category_use$Unused)))
})

test_that("a restricted ladder is distinguished from a grade used zero times", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater=="R01"] <- pmin(d$Score[d$Rater=="R01"], 3)
  w <- mfrm_analysis(d,"Person",c("Rater","Criterion"),"Score", rating_min=1, rating_max=4,
    model="PCM",step_facet="Rater",direction=speech_direction(),
    measure=list(category_support=data.frame(Level="R01",Min=1,Max=3)))
  tab <- tidy(w,"category_use")
  expect_equal(tab$Status[tab$Rater=="R01" & tab$Grade==4], "Outside rubric")
  expect_equal(sum(!tab$Allowed), 1)
  expect_equal(sum(!w$diagnostics$category_counts$Allowed), 1)
  expect_equal(summary(w)$category_use$Allowed, c("1 to 3", rep("1 to 4",3)))
  expect_equal(sum(plot(w,"category_use",draw=FALSE)$data$Label=="x"),1)
  card <- mfrmr:::.mfrm_rater_card(w,"R01","Criterion",3)
  subtab <- card$tables[["Category usage by criterion"]]
  expect_true(all(subtab$AllowedMax==3 & is.na(subtab$Cat_4)))
  expect_equal(sum(subtab$RatingRows),sum(d$Rater=="R01"))
})
