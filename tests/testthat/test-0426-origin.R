test_that("ability-only drift needs a shared ability origin even after centering", {
  d <- load_mfrmr_data("example_core")
  run <- function(group, at = 0, type = "ability_only", grouped = FALSE) {
    a <- if (grouped) NULL else data.frame(Facet = "Rater", Level = "R01", Anchor = at)
    g <- if (grouped) data.frame(Facet = "Rater", Group = group, GroupValue = at,
        Level = if (group == "A") c("R01", "R02") else c("R02", "R01"))
    fit_mfrm(d[d$Group == group, ], "Person", c("Rater","Criterion"), "Score",
      rating_min = 1, rating_max = 4, model = "GMFRM", step_facet = "Common",
      slope_facet = "Rater", spec = list(slope_type = type), anchors = a, group_anchors = g)
  }
  a <- run("A")
  b <- run("B")
  other <- run("B", 2)
  expect_true(a$readiness$ready && b$readiness$ready && other$readiness$ready)
  expect_equal(b$loglik, other$loglik, tolerance = 1e-6)
  expect_equal(b$slopes$Estimate, other$slopes$Estimate, tolerance = 1e-6)
  expect_gt(max(abs(diff(b$facets$Estimate[1:4] - other$facets$Estimate[1:4]))), .01)
  waves <- list(before = a, after = b, shifted = other)
  hidden <- c("EstWaveAligned","Offset","Drift","SE","z","pValue","Flagged")
  for (rule in c("none","mean","median")) {
    h <- detect_anchor_drift(waves, "Rater", alignment = rule,
      independent_waves = TRUE, unit_factors = c(1,1,1))
    expect_true(all(is.na(h$table[hidden])))
    expect_true(all(is.finite(h$table$EstRef) & is.finite(h$table$EstWave)))
    expect_true(all(h$table$Status[h$table$Wave == "after"] == "common_ability_origin_required"))
    expect_true(all(h$table$Status[h$table$Wave == "shifted"] == "ability_origin_anchor_conflict"))
    s <- summary(unserialize(serialize(h,NULL)))
    expect_identical(s$n_unavailable, 8L)
    expect_match(s$comparison_note, "common_ability_origin")
    expect_match(s$comparison_note, "conflicting fixed anchors")
    confirmed <- detect_anchor_drift(waves, "Rater", alignment = rule, common_ability_origin = TRUE)
    t <- confirmed$table
    expect_true(all(is.na(t[t$Wave=="shifted",hidden])))
    good <- t$Wave=="after" & t$Level!="R01"
    expect_true(all(is.finite(t$Drift[good]) & is.finite(t$SE[good])))
    expect_match(summary(confirmed)$comparison_note, "declared")
  }
  pair <- list(a, a)
  same <- detect_anchor_drift(pair, "Rater", common_ability_origin = TRUE)$table
  expect_true(all(is.na(same$Flagged)) && all(same$Status == "cross_wave_covariance_unavailable"))
  raw <- detect_anchor_drift(pair, include_person = TRUE, alignment = "none")$table
  expect_true(all(is.na(raw$Drift)))
  old <- h
  old$ability_origin <- NULL
  expect_match(summary(old)$comparison_note, "Legacy")
  expect_error(detect_anchor_drift(pair, common_ability_origin = 1), "TRUE or FALSE")
  expect_error(detect_anchor_drift(pair, common_ability = TRUE), "full name")
  ga <- run("A", grouped = TRUE)
  gb <- run("B", .3, grouped = TRUE)
  group <- detect_anchor_drift(list(ga,gb), "Criterion", common_ability_origin = TRUE)
  expect_true(all(group$table$Status == "ability_origin_anchor_conflict"))
  # The two individual anchors imply a zero group mean. Check both wave orders.
  fixed <- fit_mfrm(d[d$Group == "A", ], "Person", c("Rater","Criterion"), "Score",
    rating_min = 1, rating_max = 4, model = "GMFRM", step_facet = "Common",
    slope_facet = "Rater", spec = list(slope_type = "ability_only"),
    anchors = data.frame(Facet = "Rater", Level = c("R01","R02"), Anchor = c(-.1,.1)))
  linked <- function(x, y) detect_anchor_drift(list(x,y), "Rater", common_ability_origin = TRUE)$table
  ok <- linked(fixed, run("B", grouped = TRUE))
  expect_true(all(is.finite(ok$Drift)))
  clash <- run("B", 3, grouped = TRUE)
  expect_equal(clash$loglik, gb$loglik, tolerance = 1e-6)
  for (tab in list(linked(fixed,clash), linked(clash,fixed))) {
    expect_true(all(tab$Status == "ability_origin_anchor_conflict"))
    expect_true(all(is.na(tab[hidden])))
  }
  # One free member makes the mean compatible with a single fixed value.
  expect_true(all(is.finite(linked(a,gb)$Drift)))
  cross <- function(g, groups, value) {
    fit_mfrm(d[d$Group == g, ], "Person", c("Rater","Criterion"), "Score",
      rating_min = 1, rating_max = 4, model = "GMFRM", step_facet = "Common",
      slope_facet = "Rater", spec = list(slope_type = "ability_only"),
      group_anchors = data.frame(Facet = "Rater", Group = groups, GroupValue = value,
                                 Level = sprintf("R%02d", 1:4)))
  }
  pairs <- cross("A", c(1,1,2,2), 0)
  expect_true(all(is.finite(linked(pairs, cross("B", c(1,2,1,2), 0))$Drift)))
  expect_true(all(linked(pairs, cross("B", c(1,2,1,2), .4))$Status == "ability_origin_anchor_conflict"))
  # A non-slope facet also participates in setting the origin.
  criterion <- function(g, at, positive = NULL) {
    fit_mfrm(d[d$Group == g, ], "Person", c("Rater","Criterion"), "Score",
      rating_min = 1, rating_max = 4, model = "GMFRM", step_facet = "Common",
      slope_facet = "Rater", spec = list(slope_type = "ability_only", positive_facets = positive),
      anchors = data.frame(Facet = "Criterion", Level = "Content", Anchor = at))
  }
  ca <- criterion("A", 0)
  cb <- criterion("B", 0)
  cc <- criterion("B", 3)
  expect_equal(cb$loglik, cc$loglik, tolerance = 1e-6)
  expect_true(all(is.finite(linked(ca,cb)$Drift)))
  expect_true(all(linked(ca,cc)$Status == "ability_origin_anchor_conflict"))
  expect_error(linked(ca,criterion("B",0,"Criterion")), "signs")
  corrupt <- a
  corrupt$encoding$slope_type <- NULL
  expect_error(detect_anchor_drift(list(corrupt, corrupt)), "slope placement")
  corrupt$encoding$slope_type <- "full_predictor"
  expect_error(detect_anchor_drift(list(a, corrupt)), "slope placement")
  full <- run("A", type = "full_predictor")
  expect_error(detect_anchor_drift(list(a, full)), "slope placement")
  expect_error(detect_anchor_drift(list(full,full), common_ability_origin = TRUE), "ability_only")
  f1 <- detect_anchor_drift(list(full, run("B",0,"full_predictor")), "Rater")
  f2 <- detect_anchor_drift(list(full, run("B",2,"full_predictor")), "Rater")
  expect_true(all(is.finite(f1$table$SE)))
  expect_equal(f1$table$Drift, f2$table$Drift, tolerance = 1e-6)
  expect_equal(f1$table$SE, f2$table$SE, tolerance = 1e-6)
  expect_identical(f1$table$Flagged, f2$table$Flagged)
})

test_that("drift respects the direction of scores and original rubric bounds", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  label <- list(construct = "Accent", low_label = "None", high_label = "Strong")
  fit <- function(dir, data = d) fit_mfrm(data, "Person", facets, "Score",
    rating_min = 1, rating_max = 4, direction = dir)
  f <- fit(label)
  plain <- fit(NULL)
  reverse <- fit(modifyList(label, list(low_label = "Strong", high_label = "None")),
                 transform(d, Score = 5 - Score))
  expect_error(detect_anchor_drift(list(f, reverse)), "direction")
  expect_error(detect_anchor_drift(list(f, plain)), "direction")
  expect_error(detect_anchor_drift(list(plain, f)), "direction")
  # The pass rule does not enter the response probabilities.
  g <- fit(c(label,list(decision = "higher")))
  expect_equal(detect_anchor_drift(list(f, g))$table$Drift, rep(0, nrow(f$facets)))
  retained <- d[d$Score > 1L, ]
  expect_error(anchor_to_baseline(retained, plain, "Person", facets, "Score", "Rater",
    rating_min = 2, drift_reference = data.frame(Facet="Rater", Level="R01")), "original rating bounds")
  expect_error(anchor_to_baseline(retained, plain, "Person", facets, "Score", "Rater",
    spec = list(rating_min = 2)), "original rating bounds")
})

test_that("unsupported slope estimators distinguish total conditioning from Jeffreys JML", {
  d <- load_mfrmr_data("example_core")
  fit <- function(m) fit_mfrm(d, "Person", c("Rater","Criterion"), "Score",
      model="GMFRM", method=m, slope_facet="Rater", step_facet="Common")
  expect_error(fit("CML"), "ordinary total")
  expect_error(fit("JML_jeffreys"), "implemented only")
})
