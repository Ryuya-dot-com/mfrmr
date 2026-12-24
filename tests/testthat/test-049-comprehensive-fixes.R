test_that("fit_mfrm_testlet matches fit_mfrm interaction sign when positive_facets includes FacetA", {
  d <- load_mfrmr_data("example_bias")
  f_mml <- fit_mfrm(
    d, "Person", c("Rater", "Criterion"), "Score",
    method = "MML", model = "RSM",
    positive_facets = "Rater",
    facet_interactions = list(c("Rater", "Criterion"))
  )
  f_tst <- fit_mfrm_testlet(
    d, "Person", "Rater", c("Rater", "Criterion"), "Score",
    model = "RSM", fixed_testlet_variance = 0,
    positive_facets = "Rater",
    facet_interactions = list(c("Rater", "Criterion")),
    quad_points = 31L, inner_quad_points = 11L, verify_quadrature = TRUE
  )
  m_idx <- f_mml$interactions$LevelA == "R01" & f_mml$interactions$LevelB == "Accuracy"
  t_idx <- f_tst$interactions$LevelA == "R01" & f_tst$interactions$LevelB == "Accuracy"
  expect_equal(f_tst$interactions$Estimate[t_idx], f_mml$interactions$Estimate[m_idx], tolerance = 1e-3)
  expect_equal(sign(f_tst$interactions$Estimate[t_idx]), sign(f_mml$interactions$Estimate[m_idx]))

  # Predict parity on training rows (expected score via fair_score isn't row-level; verify rater severity parity)
  r_mml <- f_mml$facets$Estimate[f_mml$facets$Facet == "Rater"]
  r_tst <- f_tst$facets$Estimate[f_tst$facets$Facet == "Rater"]
  expect_equal(r_tst, r_mml, tolerance = 1e-3)
})

test_that("fit_mfrm_testlet anchored FairM matches fit_mfrm and RSM unused top category keeps point estimates", {
  d <- load_mfrmr_data("example_bias")
  anc <- data.frame(Facet = "Rater", Level = c("R01", "R02"), Anchor = c(1.0, 0.8), stringsAsFactors = FALSE)
  f_mml <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML", anchors = anc)
  f_tst <- fit_mfrm_testlet(
    d, "Person", "Rater", c("Rater", "Criterion"), "Score",
    anchors = anc, fixed_testlet_variance = 0,
    quad_points = 31L, inner_quad_points = 11L, verify_quadrature = TRUE
  )
  expect_equal(mean(f_tst$person$FairM), mean(f_mml$person$FairM), tolerance = 0.02)

  # RSM with declared 1..5 where 5 is unused
  f_u <- fit_mfrm_testlet(
    d, "Person", "Rater", c("Rater", "Criterion"), "Score",
    model = "RSM", rating_min = 1L, rating_max = 5L,
    quad_points = 21L, inner_quad_points = 9L, verify_quadrature = TRUE
  )
  expect_false(f_u$readiness$ready)
  expect_true("unobserved_step_category" %in% f_u$readiness$reason_codes)
  expect_equal(sum(is.finite(f_u$person$Estimate)), nrow(f_u$person))
  expect_equal(sum(is.finite(f_u$person$FairM)), nrow(f_u$person))
  expect_true(all(is.na(f_u$person$SD)))
  expect_true(all(is.na(f_u$person$FairLower)))
  expect_true(all(is.na(f_u$steps$Estimate)))
  sm_txt <- paste(capture.output(print(summary(f_u))), collapse = "\n")
  expect_false(grepl("use `model = 'RSM'`", sm_txt, fixed = TRUE))
})

test_that("mixed-case rater IDs yield locale-invariant ordering and signed differences", {
  skip_if_not_installed("withr")
  d <- load_mfrmr_data("example_bias")
  map_r <- stats::setNames(c("a1", "A2", "b1", "B2"), sort(unique(as.character(d$Rater))))
  d$Rater <- unname(map_r[as.character(d$Rater)])
  run_once <- function() {
    desc <- describe_mfrm_data(d, "Person", c("Rater", "Criterion"), "Score")
    fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
    ag <- interrater_agreement(d, person = "Person", rater = "Rater", score = "Score", context_facets = "Criterion")
    diag <- diagnose_mfrm(fit)
    list(
      desc_facets = desc$facet_level_summary,
      pair_order = desc$agreement$pairs[, c("Rater1", "Rater2")],
      fit_levels = fit$facets$Level[fit$facets$Facet == "Rater"],
      diag_agree = diag$agreement$pairs[, intersect(c("Rater1", "Rater2", "MeanDiff"), names(diag$agreement$pairs))],
      ag_pairs = ag$pairwise
    )
  }
  r_c <- withr::with_collate("C", run_once())
  r_en <- withr::with_collate("en_US.UTF-8", run_once())
  expect_identical(r_c$desc_facets$Level, r_en$desc_facets$Level)
  expect_identical(r_c$pair_order, r_en$pair_order)
  expect_identical(r_c$fit_levels, r_en$fit_levels)
  expect_identical(r_c$ag_pairs, r_en$ag_pairs)
})

test_that("near-boundary extreme rater (95/96 minimum scores) triggers warnings in fit and classification", {
  d <- load_mfrmr_data("example_bias")
  r1 <- unique(d$Rater)[1]
  idx <- which(d$Rater == r1)
  d2 <- d
  d2$Score[idx] <- min(d$Score)
  d2$Score[idx[1L]] <- min(d$Score) + 1L
  expect_warning(
    f <- fit_mfrm(d2, "Person", c("Rater", "Criterion"), "Score", method = "MML"),
    "Near-boundary extreme score concentration"
  )
  nb <- f$boundary_audit$near_boundary
  expect_s3_class(nb, "data.frame")
  expect_gte(nrow(nb), 1L)
  expect_identical(nb$Level[1L], as.character(r1))
  expect_identical(nb$Endpoint[1L], "minimum")
  sm_txt <- paste(capture.output(print(summary(f))), collapse = "\n")
  expect_match(sm_txt, "Near-boundary concentration")
  expect_warning(
    classification_table(f, cut_scores = 0),
    "Near-boundary extreme score concentration"
  )
})

test_that("ported 0.4.4 Wright grouped/rater overlays and connectivity heatmap/overlap work", {
  d <- load_mfrmr_data("example_bias")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  grp <- stats::setNames(rep(c("A", "B"), length.out = nrow(f$person)), f$person$Person)
  p1 <- plot(f, type = "wright", density_overlay = TRUE)
  p2 <- plot(f, type = "wright", person_group = grp, group_layout = "overlay")
  p3 <- plot(f, type = "wright", person_group = grp, group_layout = "columns")
  p4 <- plot(f, type = "wright", highlight_raters = c("R01", "R02"), rater_display = "infit")
  expect_s3_class(p1, "ggplot")
  expect_s3_class(p2, "ggplot")
  expect_s3_class(p3, "ggplot")
  expect_s3_class(p4, "ggplot")

  cn <- check_mfrm_connectivity(d, "Person", c("Rater", "Criterion"), score = "Score", rater_facet = "Rater", keep_graph = TRUE)
  ph <- plot(cn, type = "heatmap", collapse = TRUE)
  po <- plot(cn, type = "overlap", raters = c("R01", "R02", "R03"))
  expect_s3_class(ph, "ggplot")
  expect_s3_class(po, "ggplot")
})
