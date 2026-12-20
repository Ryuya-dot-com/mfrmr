test_that("observed rater panels retain shared-person linkage separately", {
  ratings <- expand.grid(Person = paste0("P", 1:8), Rater = paste0("R", 1:4),
                         Criterion = c("C1", "C2"), stringsAsFactors = FALSE)
  ratings$Score <- (match(ratings$Person, unique(ratings$Person)) +
                    match(ratings$Rater, unique(ratings$Rater))) %% 4L
  same_panel <- (ratings$Person %in% paste0("P", 1:4)) == (ratings$Rater %in% c("R1", "R2"))
  audit <- function(d) check_mfrm_connectivity(d, "Person", c("Rater", "Criterion"), "Score")
  separated <- audit(ratings[same_panel, ])
  expect_true(separated$connected)
  expect_equal(separated$rater_linkage$n_components, 2L)
  expect_setequal(separated$rater_linkage$components$LevelLabels, c("R1, R2", "R3, R4"))
  bridge <- audit(ratings[same_panel | ratings$Person == "P1", ])
  expect_equal(bridge$rater_linkage$n_components, 1L)
  expect_equal(bridge$rater_linkage$bridge_persons, "P1")
  redundant <- audit(ratings[same_panel | ratings$Person %in% c("P1", "P2"), ])
  expect_length(redundant$rater_linkage$bridge_persons, 0L)
  # Repeated criteria must not count as additional raters.
  fit <- function(rows) fit_mfrm(ratings[rows, ], "Person", c("Rater", "Criterion"), "Score", method = "JML")
  expect_warning(fit(same_panel), "2 components")
  expect_warning(fit(same_panel | ratings$Person == "P1"), "removed: P1")
  expect_no_warning(fit(same_panel | ratings$Person %in% c("P1", "P2")))
})

test_that("saved-calibration information validates and counts the declared rating plan", {
  data <- load_mfrmr_data("example_core")
  fit <- read_example_bundle()$fit
  context <- data[1L, c("Rater", "Criterion"), drop = FALSE]
  compute <- function(...) compute_information(fit, c(-1, 1), 3L, ...)
  one <- compute(rating_plan = transform(context, Count = 1L))
  two <- compute(rating_plan = transform(context, Count = 2L))
  expect_equal(two$test_information$Information, 2 * one$test_information$Information)
  expect_equal(two$test_information$SE, one$test_information$SE / sqrt(2))
  expect_error(compute(rating_plan = transform(context, Rater = "unknown", Count = 1L)),
               "Unknown or missing rating-plan level")
  p <- predict(fit, transform(context, theta = 0), type = "probs")
  scores <- as.numeric(colnames(p))
  expect_equal(one$test_information$Information[2L], sum(p * (scores - sum(p * scores))^2))
  average <- compute(exposure_basis = "per_person_average")
  expect_equal(sum(average$exposures$Count), nrow(data) / length(unique(data$Person)))
  expect_identical(compute()$exposure_basis, "unique_contexts")
  expect_equal(sum(compute(exposure_basis = "observed_total")$exposures$Count), nrow(data))
})

test_that("level curves respect actual exposure and the remaining plan", {
  skip_on_cran()
  fit <- read_example_bundle()$fit
  plan <- data.frame(Rater = c("R02", "R01", "R02"),
                     Criterion = c("Content", "Content", "Language"), Count = c(2L, 1L, 4L))
  get_info <- function(p, by = NULL) compute_information(fit, c(-1, 1), 3L, rating_plan = p, by = by)
  base <- get_info(plan)
  info <- get_info(plan, "Rater")
  expect_identical(info$test_information, base$test_information)
  expect_identical(info$category_curves, base$category_curves)
  expect_null(base$level_curves)
  expect_error(get_info(plan, "Person"), "fitted facet")
  expect_error(get_info(plan, c("Rater", "Criterion")), "one fitted facet")
  expect_error(plot(base, type = "level_information"), "compute_information")
  z <- info$level_information
  expect_equal(z$Count, rep(c(6, 1), 3))
  expect_equal(as.numeric(rowsum(z$Information, z$Theta)), base$test_information$Information)
  expect_equal(as.numeric(rowsum(z$InformationShare, z$Theta)), rep(1, 3))
  expect_equal(as.numeric(rowsum(z$ExpectedRating * z$Count, z$Theta)), base$test_information$ExpectedScore)
  reduced <- get_info(plan[2, ], "Rater")
  expect_equal(z$SEWithout[z$Level == "R02"], reduced$test_information$SE)
  expect_true(all(is.na(reduced$level_information$SEWithout)))
  probs <- predict(fit, transform(plan, theta = 0), type = "probs")
  cell <- subset(info$level_curves, Theta == 0 & Level == "R02")
  expect_equal(cell$Probability, unname((probs[1, ] + 2 * probs[3, ]) / 3))
  for (type in c("level_information", "ccc")) {
    p <- plot(info, type = type)
    expect_equal(nrow(ggplot2::ggplot_build(p)$layout$layout), 2)
  }
  extreme <- compute_information(fit, c(999, 1000), 2L, by = "Criterion")$level_information
  expect_true(all(is.na(extreme$InformationShare) & is.na(extreme$SEWithout)))
})

test_that("peer identities are explicit and reciprocal assignments count once per pair", {
  d <- data.frame(Student = c("A","A","B","A","C","B"), Judge = c("b","b","a","a","b","c"),
                  Criterion = c("X","Y","X","X","Y","Y"), Score = c(1,2,2,3,2,NA))
  audit <- function(...) check_mfrm_connectivity(d, "Student", c("Judge","Criterion"),
      "Score", rater_facet = "Judge", ...)$rater_linkage
  expect_warning(no_ids <- audit(), "Omitted 1 rating row")
  d <- d[!is.na(d$Score), ]
  expect_null(no_ids$peers)
  ids <- c(b = "B", a = "A", c = "C")
  groups <- c(B = 1, C = 2, A = 1)
  x <- audit(peer_ids = ids, peer_groups = groups)
  expect_identical(x[names(no_ids)], no_ids)
  expect_equal(x$peers$summary, data.frame(Assignments = 4, Self = 1, PeerAssignments = 3,
      MutualPairs = 1, OneWay = 1, WithinGroup = 2, AcrossGroups = 1))
  people <- x$peers$by_person
  people <- people[match(LETTERS[1:3], people$Person), ]
  expect_equal(people$Given, c(1,2,0))
  expect_equal(people$Received, c(1,1,1))
  expect_equal(people$Self, c(1,0,0))
  expect_equal(people$MutualPartners, c(1,1,0))
  expect_equal(people$GivenAcrossGroups, c(0,1,0))
  expect_equal(people$ReceivedAcrossGroups, c(0,0,1))
  e <- x$peers$assignments
  expect_equal(sum(e$Reciprocal), 2)
  expect_false(e$Reciprocal[e$Self])
  expect_equal(e$Person[e$CrossGroup], "C")
  expect_equal(e$RaterPerson[e$CrossGroup], "B")
  expect_error(audit(peer_groups = groups), "peer_ids")
  expect_error(audit(peer_ids = ids[-1]), "no entry")
  expect_error(audit(peer_ids = c(a = "A", b = "A")), "distinct")
  expect_error(audit(peer_ids = ids, peer_groups = groups[-2]), "no entry")
  expect_error(audit(peer_ids = c(a = "A", b = " ")), "nonblank")
  d$Judge <- toupper(d$Judge)
  expect_null(audit()$peers)
  expect_identical(audit(peer_ids = TRUE, peer_groups = groups)$peers$summary,
                   x$peers$summary)
  d$Judge <- match(d$Judge, LETTERS)
  d$Student <- match(d$Student, LETTERS)
  expect_identical(audit(peer_ids = TRUE, peer_groups = c("1"=1,"2"=1,"3"=2))$peers$summary,
                   x$peers$summary)
})

test_that("external scripts stay in linkage but outside the student peer network", {
  d <- data.frame(Student = c("A", "B", "X", "X", "Y", "X"),
                  Judge = c("b", "a", "a", "b", "c", "a"),
                  Criterion = c(1,1,1,1,1,2), Score = c(2,1,2,3,1,1))
  fixed <- data.frame(Facet = "Person", Level = c("A", "X", "Y"), Anchor = c(.4, 0, -.5))
  ids <- c(a = "A", b = "B", c = "C")
  groups <- c(A = 1, B = 2, C = 2)
  audit <- function(x = d, ext = c("Y", "X"), who = ids, teams = groups, a = fixed)
    check_mfrm_connectivity(x, "Student", c("Judge", "Criterion"), "Score",
      rating_min = 1, rating_max = 3, rater_facet = "Judge", anchors = a,
      peer_ids = who, peer_groups = teams, peer_benchmarks = ext, network = TRUE)$rater_linkage
  raw <- audit(ext = NULL, teams = NULL)
  x <- audit()
  expect_identical(x[names(x) != "peers"], raw[names(raw) != "peers"])
  expect_equal(raw$peers$summary$Assignments, 5)
  p <- x$peers
  expect_equal(p$summary, data.frame(Assignments = 2, Self = 0, PeerAssignments = 2,
    MutualPairs = 1, OneWay = 0, WithinGroup = 0, AcrossGroups = 2,
    BenchmarkScripts = 2, BenchmarkAssignments = 3, BenchmarksAcrossGroups = 1))
  expect_setequal(p$by_person$Person, names(groups))
  expect_equal(p$by_person$BenchmarksGiven, rep(1, 3))
  expect_equal(p$by_person$Given[p$by_person$Person == "C"], 0)
  expect_equal(p$benchmarks$Anchor, c(0, 0, -.5))
  expect_equal(p$benchmarks$RaterGroup, c("1", "2", "2"))
  expect_true(all(p$assignments$Reciprocal))
  expect_null(audit(teams = NULL)$peers$benchmarks$RaterGroup)
  only <- audit(d[3:6, ], a = fixed[-1, ])$peers
  expect_equal(nrow(only$assignments), 0)
  expect_equal(only$summary$BenchmarkAssignments, 3)
  expect_equal(sum(only$by_person$Given), 0)
  expect_error(audit(who = NULL, teams = NULL), "peer_ids")
  expect_error(audit(ext = "A"), "participant")
  expect_error(audit(ext = c("X","X")), "distinct")
  expect_error(audit(ext = "B"), "fixed person")
  expect_error(audit(ext = "unknown"), "observed scripts")
  expect_error(audit(a = NULL), "fixed person")
  expect_error(audit(teams = groups[-3]), "no entry")
})
