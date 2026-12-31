test_that("table output preserves factor labels and tested probabilities before renaming", {
  a <- data.frame(ID = ordered(c("002", NA, "001"), levels = c("002","001")),
                  pValue = c(.00001, .001, 1), ObsProb = c(.00001, .001, 1))
  md <- format_mfrm_table(a, engine = "markdown")
  expect_match(md, "| 002 | &lt; .001 | 0.000 |", fixed = TRUE)
  expect_match(md, "| NA | .001 | 0.001 |", fixed = TRUE)
  expect_match(md, "| 001 | 1.000 | 1.000 |", fixed = TRUE)
  renamed <- .mfrm_apa_rename_cols(5L, data.frame(
    pValue = c(0, NA), pAdj = c(.12345, .9999999), SandwichP = c(.00001, .001), ObsProb = c(.00001, 1)))
  expect_identical(renamed$p, c("< .001", NA_character_))
  expect_identical(renamed$p_adj, c(".12345", "> .999"))
  expect_identical(renamed[["p (Sandwich)"]], c("< .001", ".00100"))
  expect_identical(renamed$ObsProb, c(.00001, 1))

  d <- load_mfrmr_data("example_core")
  fields <- c("Person", "Rater", "Criterion")
  d[fields] <- lapply(d[fields], factor)
  w <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score")
  expect_match(format_mfrm_table(w, "unexpected"), "| P023 | R02 | Content |", fixed = TRUE)
  md <- render_mfrm_report(w)
  expect_match(md, "| 71 | P023 | R02 | Content |", fixed = TRUE)
  expect_match(md, "| &lt; .001 | ready |", fixed = TRUE)
  html <- render_mfrm_report(w, format = "html")
  expect_match(html, "<td>P023</td><td>R02</td><td>Content</td>", fixed = TRUE)
  expect_match(html, "<td>&lt; .001</td>", fixed = TRUE)
})

test_that("the methods draft distinguishes benchmarks, regressions and group constraints", {
  d <- load_mfrmr_data("example_core")
  d$group <- as.numeric(factor(d$Person)) %% 2
  people <- unique(d$Person)
  anchor <- data.frame(Facet = "Person", Level = people, Anchor = seq(-1, 1, length.out = length(people)))
  fit <- function(...) fit_mfrm(d, "Person", c("Rater","Criterion"), "Score", ...)
  f <- fit(anchors = anchor)
  methods <- summary(f)$methods_specification
  expect_match(methods, "all person measures were fixed")
  expect_false(grepl("quadrature|EAP|NA logits", methods))
  w <- mfrm_workflow(d, "Person", c("Rater","Criterion"), "Score", fit = f)
  meta <- summary(w)$metadata$calibration
  expect_identical(meta$PersonScoring, "fixed_anchor")
  expect_true(is.na(meta$QuadraturePoints))
  expect_identical(glance(f)$score_method, "fixed_anchor")
  r <- fit(population_formula = ~ 0 + group, person_data = unique(d[c("Person","group")]))
  expect_match(summary(r)$methods_specification, "latent regression on group without an intercept")
  g <- fit(group_anchors = data.frame(Facet = "Rater", Level = c("R01","R02"), Group = "AB", GroupValue = .25))
  expect_match(summary(g)$methods_specification, "1 group anchor constraint")
})

test_that("DFF row and axis labels reflect the same matched-score subtraction", {
  d <- load_mfrmr_data("example_core")
  d$Group <- rep(LETTERS[1:3], length.out = length(unique(d$Person)))[match(d$Person,unique(d$Person))]
  for (pos in c(FALSE, TRUE)) {
    w <- mfrm_analysis(d, "Person", c("Rater","Criterion"), "Score",
      positive_facets = if (pos) "Rater", dff_group = "Group", dff_method = "mh", dff_min_obs = 3)
    direct <- plot(analyze_dff(w$fit, "Rater", "Group", data = d, method = "mh", min_obs = 3), type = "pairwise")
    wf <- plot(w, "dff_pairwise", draw = FALSE)
    w$diagnostics$dff_settings$facet_sign <- NULL
    old <- plot(w, "dff_pairwise", draw = FALSE)
    for (p in list(direct, wf, old)) {
      expect_match(p$labels$x, if (pos) "Focal - Reference" else "Reference - Focal")
      i <- with(p$data, Level == "R04" & FocalGroup == "C" & ReferenceGroup == "A")
      expect_equal(sum(i), 1)
      expect_equal(as.character(p$data$Elem[i]), if (pos) "R04 | C - A" else "R04 | A - C")
      expect_equal(p$data$Est[i], if (pos) -5/6 else 5/6)
    }
  }
})

test_that("reference ladders cannot expose withheld GMFRM slopes", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater == "R01" & d$Score == 1] <- 2
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater","Criterion"), "Score",
    model = "GMFRM", step_facet = "Rater", slope_facet = "Rater",
    rating_min = 1, rating_max = 4))
  expect_true(any(f$steps$Identified))
  labels <- format_mfrm_table(f, "slopes", engine = "data.frame")
  expect_true(all(grepl("Fitted discrimination", labels$Scale)))
  expect_false(any(is.finite(labels$Estimate)))
  for (type in c("steps","category_curves")) {
    p <- plot(f, type)
    expect_match(paste(attr(p, "mfrm_notes"), collapse = " "), "Unidentified discrimination")
    expect_length(p$layers, 0L)
    expect_match(p$labels$caption, "Category curves withheld")
    expect_false(any(is.finite(p$data$Probability)))
    expect_silent(ggplot2::ggplotGrob(p))
  }
  if (requireNamespace("plotly", quietly = TRUE)) {
    widget <- plot(f, "steps", interactive = TRUE)
    expect_false(any(vapply(widget$x$data, function(z) identical(z$mode, "lines"), TRUE)))
    expect_match(paste(attr(widget, "mfrm_notes"), collapse = " "), "Unidentified discrimination")
  }
})

test_that("an explicit construct follows the fit into reference grades and diagnostics", {
  d <- load_mfrmr_data("example_core")
  dir <- list(construct = "Accent", low_label = "No accent", high_label = "Strong accent")
  f <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score",
                rating_min = 1, rating_max = 4, direction = dir)
  ref <- unique(d[c("Person","Criterion")])
  ref$Score <- 4
  a <- interrater_agreement(f, reference = ref, unit = c("Person","Criterion"),
                            rater = "Rater", reference_score = "Score")
  expect_equal(a$table$BelowReference[1], 153)
  expect_equal(a$table$MeanReferenceMinusObserved[1], 1.390625)
  expect_true(with(a$table, all(Matches + BelowReference + AboveReference == Compared)))
  expect_false(any(c("Harsher", "MoreLenient") %in% names(a$table)))
  p <- plot(diagnose_mfrm(f), type = "pathway", facet = "Rater")
  expect_identical(p$labels$caption, plot(f, "pathway", facet = "Rater")$labels$caption)
  q <- plot(f, "qc")
  strips <- q$facet$params$labeller(data.frame(Panel = levels(q$data$Panel)))
  expect_match(strips$Panel[2], "Accent")
  expect_error(plot(f, "fit_sensitivity", half_widths = c(.21,.21)), "two distinct")
  info <- compute_information(f, by = "Rater")
  for (type in c("information","ccc","level_information")) {
    fig <- plot(info, type)
    expect_match(fig$labels$x, "Accent")
    expect_match(fig$labels$caption, "4 = Strong accent")
  }
})

test_that("agreement uses the current occasion and accepted roles share the same decision status", {
  d <- load_mfrmr_data("example_core")
  d$Occ <- 1L
  f <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score")
  w <- mfrm_workflow(d, "Person", c("Rater","Criterion"), "Score", fit = f, occasion = "Occ")
  w <- step_mfrm_diagnose(w)
  expect_true(NROW(summary(w)$report_tables[["Observed inter-rater agreement"]]) > 0)
  w$data$Occ <- as.integer(factor(d$Rater))
  tabs <- summary(w)$report_tables
  expect_null(tabs[["Observed inter-rater agreement"]])
  expect_match(tabs[["Agreement availability"]]$Reason, "No rating units")
  d$Teacher <- d$Rater
  d$RaterTask <- d$Criterion
  rec <- list(plan = d[c("Person","Teacher","RaterTask")], rater = "Teacher",
              sharing = "random", dependence = "independent", missing = "none")
  w <- mfrm_analysis(d, "Person", c("Teacher","RaterTask"), "Score",
                     measure = list(spec = list(rating_records = rec)), cut_scores = list(fair = 2.5))
  expect_identical(w$spec$rater_facet, "Teacher")
  expect_identical(summary(w)$decisions$InferenceStatus, "ready")
  expect_false(any(grepl("Cutoff decisions require review", capture.output(print(w)))))
})

test_that("conditional anchor diagnostics are invariant under common shifts of the rubric", {
  d <- load_mfrmr_data("example_core")
  run <- function(shift) {
    d$Score <- d$Score + shift
    f <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score",
                  anchors = data.frame(Facet = "Rater", Level = "R01", Anchor = 0))
    w <- mfrm_workflow(d, "Person", c("Rater","Criterion"), "Score", fit = f)
    step_mfrm_diagnose(w)$diagnostics$report_statistics$displacement
  }
  expect_equal(run(1e9), run(0), tolerance = 1e-9)
})
