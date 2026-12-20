rank_example <- function() {
  d <- data.frame(Writer = c("p1", "p1", "p2", "p2", "p3"),
                  Rater = c("A", "B", "B", "C", "C"),
                  Essay = c("1", "1", "1", "2", "1"), Score = c(0, 1, 2, 1, 0))
  rbind(transform(d, Criterion = "C1"), transform(d, Criterion = "C2", Score = 2 - Score))
}

rank_audit <- function(d = rank_example(), facets = c("Rater", "Criterion"), ...) {
  check_mfrm_connectivity(d, "Writer", facets, "Score", design_rank = TRUE, ...)
}

test_that("plain calls preserve the original list and can request rank without a graph", {
  d <- rank_example()
  plain <- check_mfrm_connectivity(d, "Writer", c("Rater", "Criterion"), "Score")
  expect_identical(plain, check_mfrm_connectivity(d, "Writer", c("Rater", "Criterion"),
                                                 "Score", design_rank = FALSE))
  expect_null(plain$design_rank)
  g <- rank_audit()
  expect_s3_class(g, "mfrm_connectivity")
  expect_identical(unclass(g)[names(plain)], plain)
  expect_null(g$graph)
  expect_identical(summary(g)$design_rank, g$design_rank)
  expect_output(print(g), "design rank: 6 of 6")
  expect_error(plot(g), "keep_graph")
  for (bad in list(NA, 1L, NULL, "TRUE", c(TRUE, FALSE), matrix(TRUE)))
    expect_error(check_mfrm_connectivity(d, "Writer", "Rater", "Score", design_rank = bad),
                 "design_rank")
})

test_that("a connected graph can have confounded person and facet effects", {
  id <- rank_audit(response_id = "Essay")
  extra <- rank_audit(facets = c("Rater", "Essay", "Criterion"), response_id = "Essay")
  expect_true(id$connected && extra$connected)
  expect_true(id$design_rank$full_rank)
  expect_identical(id$design_rank$rank, 6L)
  expect_identical(id$design_rank$deficit, 0L)
  expect_false(extra$design_rank$full_rank)
  expect_identical(extra$design_rank$columns, 7L)
  expect_identical(extra$design_rank$deficit, 1L)
  expect_output(print(extra), "cannot be separated")
  expect_identical(summary(extra, "response")$design_rank, summary(extra)$design_rank)
  for (u in c("person", "response")) {
    expect_identical(summary(id, u)$shared, summary(extra, u)$shared)
    expect_identical(summary(id, u)$components, summary(extra, u)$components)
  }
  expect_equal(nrow(summary(id, "response")$components), 2L)
  expect_identical(rank_audit(model = "PCM", step_facet = "Criterion")$design_rank,
                   id$design_rank)
  expect_identical(rank_audit(facets = c("Rater", "Essay", "Criterion"),
                              dummy_facets = "Essay")$design_rank, id$design_rank)
})

test_that("only retained assignments contribute to rank, including extreme scores", {
  d <- rank_example()
  ref <- rank_audit()$design_rank
  expect_warning(repeated <- rank_audit(rbind(d, d)), "Repeated")
  expect_identical(repeated$design_rank, ref)
  expect_warning(omitted <- rank_audit(rbind(d, transform(d[1, ], Writer = "new",
                                                        Rater = "Z", Score = NA))), "Omitted")
  expect_identical(omitted$design_rank, ref)
  boundary <- rank_audit(transform(d, Score = 0), rating_min = 0, rating_max = 2)
  expect_equal(boundary$n_extreme_min, 3)
  expect_identical(boundary$design_rank, ref)
  reversed <- rank_audit(d[nrow(d):1, ], facets = c("Criterion", "Rater"))
  expect_identical(reversed$design_rank$rank, ref$rank)
  expect_identical(reversed$design_rank$columns, ref$columns)
})

test_that("disconnected panels, constant levels and fixed dummy facets have distinct ranks", {
  d <- data.frame(Writer = 1:4, Rater = c("A", "A", "B", "B"), Criterion = "C", Score = 0:1)
  split <- rank_audit(d, "Rater")
  expect_equal(split$n_subsets, 2L)
  expect_identical(split$design_rank$deficit, 1L)
  shared <- rank_audit(d)
  expect_true(shared$connected)
  expect_identical(shared$design_rank$deficit, 1L)
  dummy <- rank_audit(d, dummy_facets = c("Rater", "Criterion"))
  expect_identical(dummy$design_rank$rank, 4L)
  expect_true(dummy$design_rank$full_rank)
  expect_length(dummy$design_rank$facets, 0L)
  # Several distinct assignments reduce to identical rows after omitting a dummy.
  dup <- rank_audit(rank_example(), dummy_facets = "Criterion")
  expect_identical(dup$design_rank$rank, 5L)
})

test_that("nested response levels and a wide design agree with independent QR", {
  d <- expand.grid(Writer = 1:4, Rater = 1:2, Criterion = 1:2)
  d$Essay <- paste(d$Writer, d$Rater)
  d$Score <- rep(0:1, 8)
  for (x in list(d, d[-c(1, 2, 3, 4, 5, 6, 7), ])) {
    g <- rank_audit(x, c("Criterion", "Essay", "Rater"))
    X <- stats::model.matrix(~ factor(Writer) + factor(Criterion) + factor(Essay) + factor(Rater), x)
    expect_identical(g$design_rank$rank, qr(X)$rank)
    expect_identical(g$design_rank$columns, ncol(X))
    expect_false(g$design_rank$full_rank)
  }
})

test_that("fixed criteria on opposite panels resolve the split without changing overlap", {
  # Seed 43130001, true panel gap zero. Each panel scores two of four criteria.
  d <- readRDS(test_path("fixtures", "split-43130001.rds"))
  fixed <- data.frame(Facet = "Criterion", Level = paste0("C", 1:3),
                      Anchor = c(-.45, -.15, .15))
  check <- function(k) check_mfrm_connectivity(
    d, "Person", c("Rater", "Criterion"), "Score", anchors = fixed[c(1, k), ],
    keep_graph = TRUE, rating_min = 1, rating_max = 5)
  same <- check(2)
  across <- check(3)
  expect_identical(same$design_rank$rank, 66L)
  expect_identical(across$design_rank$rank, 67L)
  for (x in list(same, across)) {
    expect_identical(x$design_rank$columns, 67L)
    expect_equal(x$n_obs, 240)
    expect_equal(sum(summary(x)$shared$Shared), 60)
  }
  expect_identical(same$graph, across$graph)
  expect_identical(same$rater_links, across$rater_links)
  expect_identical(same$rater_groups, across$rater_groups)
  expect_match(same$diagnosis, "cannot be separated")
  expect_match(across$diagnosis, "conditional on anchors for Criterion")
  subtitle <- plot(across)$labels$subtitle
  expect_match(subtitle, "Facet anchors.*Rank 67/67")

  # A single mean across panels constrains only one linear combination.
  means <- function(groups) {
    g <- data.frame(Facet = "Criterion", Level = paste0("C", 1:4),
                    Group = groups, GroupValue = 0)
    check_mfrm_connectivity(d, "Person", c("Rater", "Criterion"), "Score",
                            group_anchors = g, design_rank = TRUE)$design_rank
  }
  pooled <- means(c("both", "both", "both", "both"))
  separate <- means(c("a", "a", "b", "b"))
  expect_identical(c(pooled$rank, pooled$columns), c(67L, 68L))
  expect_identical(c(separate$rank, separate$columns), c(67L, 67L))
})

test_that("anchored PCM locations agree with an explicit constrained design", {
  d <- rank_example()
  # Unknowns are three abilities, three severities and two difficulties.
  # Fix p1, rater A and the B/C mean. Criterion locations sum to zero.
  e <- diag(8)
  X <- e[match(d$Writer, unique(d$Writer)), ] - e[3 + match(d$Rater, LETTERS), ] -
    e[6 + match(d$Criterion, c("C1", "C2")), ]
  C <- rbind(e[1, ], e[4, ], (e[5, ] + e[6, ])/2, e[7, ] + e[8, ])
  expected <- c(qr(rbind(X, C))$rank, ncol(X)) - qr(C)$rank
  audit <- function(x, ...) {
    a <- data.frame(Facet = c("Writer", "Rater"), Level = c("p1", "A"), Anchor = c(-.5, .1))
    g <- data.frame(Facet = "Rater", Level = c("B", "C"), Group = "pair", GroupValue = .2)
    check_mfrm_connectivity(x, "Writer", c("Rater", "Criterion"), "Score",
                            model = "PCM", step_facet = "Criterion", anchors = a,
                            group_anchors = g, response_id = "Essay", ...)
  }
  h <- audit(d)
  expect_identical(c(h$design_rank$rank, h$design_rank$columns), expected)
  expect_identical(h$design_rank$fixed_persons, 1L)
  expect_identical(h$design_rank$anchored_facets, "Rater")
  subtitle <- plot(h)$labels$subtitle
  expect_match(subtitle, "Fixed abilities and facet anchors")
  renamed <- transform(d[nrow(d):1, ], Criterion = ifelse(Criterion == "C1", "z", "a"))
  expect_identical(audit(renamed)$design_rank, h$design_rank)
  expect_warning(dup <- audit(rbind(d, d[1, ])), "Repeated")
  expect_warning(omit <- audit(rbind(d, transform(d[1, ], Writer = "extra", Score = NA))), "Omitted")
  expect_identical(dup$design_rank, h$design_rank)
  expect_identical(omit$design_rank, h$design_rank)
  off <- audit(d, design_rank = FALSE)
  expect_null(off$design_rank)
  expect_identical(summary(h)$shared, summary(off, "person")$shared)
  expect_identical(summary(h, "response")$shared, summary(off, "response")$shared)
  expect_identical(plot(h)$data, plot(off)$data)
})

test_that("fixed locations, disconnected assignments and empty reduced designs retain their ranks", {
  d <- data.frame(Writer = 1:4, Rater = c("A", "A", "B", "B"), Score = 0:1)
  fixed <- data.frame(Facet = "Rater", Level = c("A", "B"), Anchor = 0)
  one <- rank_audit(d, "Rater", anchors = fixed[1, ])
  expect_identical(c(one$design_rank$rank, one$design_rank$columns), c(4L, 5L))
  observed <- rank_audit(d, "Rater", keep_graph = TRUE)
  both <- rank_audit(d, "Rater", anchors = fixed, keep_graph = TRUE)
  # The model links the two anchored levels. No person was rated by both.
  expect_identical(both$n_subsets, 1L)
  expect_identical(both$graph, observed$graph)
  both_summary <- summary(both)
  expect_identical(both_summary$components, summary(observed)$components)
  expect_identical(nrow(both_summary$components), 2L)
  expect_identical(nrow(both_summary$shared), 0L)
  subtitle <- plot(both)$labels$subtitle
  expect_match(subtitle, "Groups 2.*Facet anchors.*1 group")
  pooled <- data.frame(Facet = "Rater", Level = c("A", "B"), Group = "all", GroupValue = 0)
  mean_only <- rank_audit(d, "Rater", group_anchors = pooled, keep_graph = TRUE)
  expect_identical(mean_only$n_subsets, 1L)
  expect_identical(mean_only$design_rank$deficit, 1L)
  expect_identical(mean_only$graph, observed$graph)
  expect_identical(mean_only$rater_links, observed$rater_links)
  expect_false(grepl("graph is connected", mean_only$diagnosis))
  expect_identical(c(both$design_rank$rank, both$design_rank$columns), c(4L, 4L))
  people <- data.frame(Facet = "Writer", Level = as.character(1:4), Anchor = 0)
  all_fixed <- rank_audit(d, "Rater", anchors = rbind(fixed, people), keep_graph = TRUE)
  expect_identical(c(all_fixed$design_rank$rank, all_fixed$design_rank$columns), c(0L, 0L))
  subtitle <- plot(all_fixed)$labels$subtitle
  expect_match(subtitle, "No free location effects")
  dummy <- rank_audit(transform(d, Criterion = 1:4), anchors = fixed, dummy_facets = "Criterion")
  expect_identical(dummy$design_rank, both$design_rank)
  # With unknown abilities, repeated rows on the same facet add no information.
  expect_warning(dup <- rank_audit(rbind(d, d), "Rater", anchors = fixed[1, ]), "Repeated")
  expect_identical(dup$design_rank, one$design_rank)
})

test_that("unsupported constraints return a reason and leave connectivity available", {
  cov <- data.frame(Rater = c("A", "B", "C"), Experience = 1:3)
  for (g in list(rank_audit(model = "GPCM", step_facet = "Criterion"),
                 rank_audit(facet_formulas = list(Rater = ~ Experience), facet_data = list(Rater = cov)))) {
    expect_true(g$connected)
    expect_true(is.na(g$design_rank$full_rank))
    expect_true(all(is.na(unlist(g$design_rank[c("rank", "columns", "deficit")]))))
    expect_true(!is.na(g$design_rank$reason) && nzchar(g$design_rank$reason))
    expect_output(print(g), "not assessed")
  }
})

test_that("large blocks are absorbed before any dense rank calculation", {
  n <- 3000L
  d <- data.frame(P = rep(seq_len(n), 2), Task = rep(1:2, each = n),
                  Form = rep(1:3, length.out = 2 * n), Score = 0:1)
  audit <- function(d) check_mfrm_connectivity(d, "P", c("Task", "Form"), "Score",
                                               design_rank = TRUE)
  # Each person stays on the same form. Two form effects cannot be separated.
  expect_identical(audit(d)$design_rank$deficit, 2L)
  d$Task <- c(seq_len(n), 2:n, 1L)
  large <- audit(d)
  expect_true(large$connected)
  expect_identical(large$design_rank$columns, 6001L)
  expect_true(is.na(large$design_rank$full_rank))
  expect_match(large$design_rank$reason, "size limit")
  a <- data.frame(Facet = "Form", Level = "1", Anchor = 0)
  anchored <- check_mfrm_connectivity(d, "P", c("Task", "Form"), "Score",
                                      anchors = a, design_rank = TRUE)
  expect_identical(anchored$design_rank$columns, 6001L)
  expect_true(is.na(anchored$design_rank$full_rank))
  expect_match(anchored$design_rank$reason, "size limit")
})

test_that("graph output checks rank by default and names the scope of each finding", {
  skip_on_cran()
  d <- rank_example()
  graph <- function(...) check_mfrm_connectivity(d, "Writer", c("Rater", "Essay", "Criterion"),
                                                 "Score", ...)
  g <- graph(response_id = "Essay")
  expect_identical(g$design_rank, graph(keep_graph = TRUE)$design_rank)
  expect_match(g$diagnosis, "connected.*cannot be separated")
  expect_output(print(g), "full graph is connected")
  expect_output(print(summary(g)), "cannot be separated")
  expect_identical(summary(g, "response")$diagnosis, g$diagnosis)
  expect_identical(summary(g)$model, summary(g, "response")$model)
  expect_s3_class(summary(g), "summary.mfrm_connectivity")
  expect_false(grepl("Each Essay belongs", g$diagnosis))
  d$Essay <- paste(d$Writer, d$Essay)
  nested <- graph(response_id = "Essay")
  expect_match(nested$diagnosis, "Each Essay belongs to one Writer")
  expect_match(nested$diagnosis, "response_id")
  off <- graph(response_id = "Essay", design_rank = FALSE)
  expect_null(off$design_rank)
  expect_null(off$diagnosis)
  expect_identical(summary(nested)$shared, summary(off)$shared)
  expect_identical(plot(nested)$data, plot(off)$data)
  expect_false(grepl("Rank", plot(off)$labels$subtitle))
  expect_match(rank_audit()$diagnosis, "No rank deficit")
})

test_that("rank labels distinguish full, disconnected, unavailable and projected groups", {
  g <- rank_audit(facets = c("Rater", "Essay", "Criterion"), response_id = "Essay")
  for (type in c("assignment", "components", "raters", "facets")) {
    p <- plot(g, type, unit = "response", facets = if (type == "facets") c("Writer", "Rater"))
    expect_match(p$labels$subtitle, "Groups 2")
    expect_match(p$labels$subtitle, "Full design.*1 group.*Rank 6/7")
    expect_match(p$labels$subtitle, "Some effects cannot be separated")
  }
  split <- rank_audit(data.frame(Writer = 1:4, Rater = c("A", "A", "B", "B"), Score = 0:1),
                      "Rater", keep_graph = TRUE)
  expect_match(split$diagnosis, "separate groups")
  subtitle <- plot(split)$labels$subtitle
  expect_match(subtitle, "2 groups.*Rank 4/5")
  expect_output(print(summary(split)), "No rater pair")
  off <- rank_audit(model = "GPCM", step_facet = "Criterion", keep_graph = TRUE)
  subtitle <- plot(off)$labels$subtitle
  expect_match(subtitle, "Rank not assessed")
  expect_match(summary(off)$diagnosis, "Only additive RSM and PCM")
  expect_false(grepl("No rank deficit", subtitle))
  subtitle <- plot(rank_audit(keep_graph = TRUE))$labels$subtitle
  expect_match(subtitle, "No rank deficit")
})

test_that("the interactive network retains both messages", {
  skip_on_cran()
  skip_if_not_installed("plotly")
  g <- rank_audit(facets = c("Rater", "Essay", "Criterion"), response_id = "Essay")
  title <- plot(g, unit = "response", interactive = TRUE)$x$layout$title$text
  expect_match(title, "Groups 2")
  expect_match(title, "Full design.*1 group.*Rank 6/7")
  expect_match(title, "Some effects cannot be separated")
})

test_that("fitted outputs explain only a method-specific finding", {
  d <- expand.grid(Writer = 1:3, Rater = c("A", "B"), Essay = 1:2, Criterion = 1:2)
  d$Score <- (d$Writer + as.integer(d$Rater) + d$Essay + d$Criterion) %% 3
  d$Essay <- paste(d$Writer, d$Essay)
  facets <- c("Rater", "Essay", "Criterion")
  for (method in c("JML", "CML", "MML")) {
    fit <- suppressWarnings(fit_mfrm(d, "Writer", facets, "Score", method = method))
    msg <- if (method == "MML") "rely on population assumptions" else "cannot be separated"
    expect_true(fit$connectivity$connected)
    expect_output(print(fit), msg)
    expect_output(print(summary(fit)), msg)
    wf <- mfrm_workflow(d, "Writer", facets, "Score", fit = fit)
    expect_output(print(wf), msg)
  }
  expect_silent(.mfrm_print_fit_linkage(list(connected = TRUE), list(reason_codes = "solver_error")))
  expect_silent(.mfrm_print_fit_linkage(list(connected = FALSE),
                                       list(reason_codes = "conditional_location_rank_deficient")))
})
