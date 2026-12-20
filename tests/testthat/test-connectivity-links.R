link_assignment <- function(exchange = FALSE) {
  d <- expand.grid(Person = paste0("P", 1:8), Criterion = paste0("C", 1:4),
                   stringsAsFactors = FALSE)
  i <- match(d$Person, unique(d$Person))
  j <- match(d$Criterion, unique(d$Criterion))
  d$Rater <- ifelse(j <= 2, "A", "B")
  if (exchange) d$Rater[i == 8 & j %in% 2:3] <- c("B", "A")
  d$Score <- (i + j) %% 3
  d
}

link_fixed <- data.frame(Facet = "Person", Level = paste0("P", 1:8),
                         Anchor = seq(-.7, .7, length.out = 8))

link_check <- function(d, anchors = NULL, keep_graph = TRUE, ...) {
  check_mfrm_connectivity(d, "Person", c("Rater", "Criterion"), "Score",
                          anchors = anchors, keep_graph = keep_graph, ...)
}

test_that("common persons can hide disjoint criterion assignments even under fixed abilities", {
  d <- link_assignment()
  for (n in c(0L, 2L, 8L)) {
    anchors <- if (n) link_fixed[seq_len(n), ]
    g <- link_check(d, anchors)
    expect_true(g$connected)
    expect_identical(g$rater_links, data.frame(Through = c("Person", "Criterion"),
      Levels = c(8L, 4L), SharedLevels = c(8L, 0L), CommonToAll = c(8L, 0L), Groups = 1:2))
    expect_identical(g$rater_groups$Group, c(1L, 1L, 1L, 2L))
    expect_identical(g$design_rank$fixed_persons, n)
    expect_identical(g$design_rank$columns, if (n) 13L - n else 12L)
    expect_identical(g$design_rank$deficit, 1L)
    expect_match(g$diagnosis, "2 groups through Criterion")
    expect_match(g$diagnosis, "severity is confounded with Criterion")
    link_summary <- summary(g)
    expect_identical(link_summary$rater_links, g$rater_links)
    expect_identical(link_summary$rater_groups, g$rater_groups)
    expect_output(print(link_summary), "CommonToAll")
    subtitle <- plot(g)$labels$subtitle
    expect_match(subtitle, "Person 1.*Criterion 2")
    if (n) expect_match(subtitle, "Fixed abilities")
    changed <- link_check(link_assignment(TRUE), anchors)
    expect_identical(changed$rater_links$Groups, c(1L, 1L))
    expect_identical(changed$rater_links$CommonToAll, c(8L, 2L))
    expect_true(changed$design_rank$full_rank)
    expect_false(grepl("confounded", changed$diagnosis))
  }
  pcm <- link_check(d, link_fixed, model = "PCM", step_facet = "Criterion")
  expect_identical(pcm$design_rank, link_check(d, link_fixed)$design_rank)
})

test_that("shared criteria can hide disjoint person assignments", {
  d <- expand.grid(Person = 1:8, Criterion = c("C1","C2"), Slot = 1:2)
  d$Rater <- LETTERS[2L * (d$Person > 4L) + d$Slot]
  d$Score <- (d$Person + d$Slot) %% 3
  g <- link_check(d)
  expect_true(g$connected)
  expect_identical(g$rater_links$Groups, 2:1)
  expect_identical(g$rater_links$SharedLevels, c(8L, 2L))
  expect_identical(g$rater_links$CommonToAll, c(0L, 2L))
  expect_match(g$diagnosis, "one group through Criterion and 2 groups through Person")
  expect_match(g$diagnosis, "shared scripts")
  expect_identical(g$design_rank$deficit, 1L)
  anchors <- data.frame(Facet = "Person", Level = c("1","5"), Anchor = c(-.5,.5))
  h <- link_check(d, anchors)
  expect_identical(h$rater_links, g$rater_links)
  expect_true(h$design_rank$full_rank)
  expect_match(h$diagnosis, "2 fixed abilities")
  expect_false(grepl("cannot be separated", h$diagnosis))
})

test_that("fixed abilities affect rank only in the appropriate components", {
  d <- data.frame(Person = 1:4, Rater = c("A","A","B","B"), Score = 0:1)
  check <- function(ids, ...) {
    a <- data.frame(Facet = "Person", Level = as.character(ids), Anchor = 0)
    check_mfrm_connectivity(d, "Person", "Rater", "Score", anchors = a, design_rank = TRUE, ...)
  }
  expect_identical(check(1:2)$design_rank$deficit, 1L)
  expect_identical(check(c(1,3))$design_rank$deficit, 0L)
  expect_identical(check(c(1,3))$n_subsets, 2L)
  expect_identical(check(1:4)$design_rank$rank, 2L)
  expect_identical(check(1:2, dummy_facets = "Rater")$design_rank$rank, 2L)
  expect_identical(check(1:4, dummy_facets = "Rater")$design_rank$columns, 0L)
})

test_that("links use retained rows and distinct levels for custom, active columns", {
  d <- link_assignment()
  d$Prompt <- ifelse(d$Rater == "A", "A", "B")
  d$Item <- d$Criterion
  names(d)[c(1,3)] <- c("Student", "Judge")
  run <- function(d, ...) check_mfrm_connectivity(d,"Student",c("Judge","Item","Prompt"),
    "Score",rater_facet="Judge",design_rank=TRUE, ...)
  no_graph <- run(d, dummy_facets = "Item")
  expect_null(no_graph$graph)
  expect_null(no_graph$rater_groups)
  expect_identical(no_graph$rater_links$Through, c("Student","Prompt"))
  expect_identical(no_graph$rater_links$Groups, 1:2)
  expect_null(run(d, dummy_facets = "Judge")$rater_links)
  expect_null(link_check(link_assignment(), design_rank = FALSE)$rater_links)
  expect_warning(rep <- run(rbind(d, d[1, ])), "Repeated")
  expect_identical(rep$rater_links, run(d)$rater_links)
  expect_warning(omit <- run(rbind(d, transform(d[1, ], Judge = "B", Score = NA))), "Omitted")
  expect_identical(omit$rater_links, run(d)$rater_links)
  a <- data.frame(Facet = "Item", Level = c("C1","C3"), Anchor = 0)
  anchored <- run(d, anchors = a)
  # Judge and Prompt are identical, even though Item has external anchors.
  expect_identical(anchored$design_rank$deficit, 1L)
  expect_identical(anchored$rater_links, run(d)$rater_links)
  expect_false(grepl("confounded with Item", anchored$diagnosis))
})

test_that("JML with known persons distinguishes within and across criterion groups", {
  for (exchange in c(FALSE, TRUE)) {
    d <- link_assignment(exchange)
    f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater","Criterion"), "Score",
                                  method = "JML", anchors = link_fixed))
    r <- mfrm_contrasts(f, list(AB = c(A=1,B=-1)), "Rater")$estimates
    cts <- mfrm_contrasts(f, list(C12 = c(C1=1,C2=-1), C13 = c(C1=1,C3=-1)),
                          "Criterion")$estimates
    status <- if (exchange) "provided" else "unidentified_contrast"
    expect_identical(r$Status, status)
    expect_identical(cts$Status, c("provided", status))
    expect_identical(is.finite(r$NonuniqueValue), !exchange)
    expect_identical(is.finite(cts$NonuniqueValue), c(FALSE, !exchange))
    if (!exchange) {
      expect_true(is.na(r$Estimate) && is.na(r$SE))
      expect_identical(summary(f)$rater_links, link_check(d)$rater_links)
      expect_output(print(f), "groups through Criterion")
      expect_output(print(summary(f)), "groups through Criterion")
    }
  }
})
