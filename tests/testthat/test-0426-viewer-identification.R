identification <- new.env(parent = baseenv())
sys.source(system.file("viewer", "identification.R", package = "mfrmr", mustWork = TRUE),
           identification)

viewer_effects <- function(d, facets, ...) {
  links <- check_mfrm_connectivity(d, "Unit", facets, "Score", design_rank = TRUE, ...)
  identification$viewer_identification(d, "Unit", facets, links$design_rank)
}

test_that("nested units, nested responses and equivalent labels have distinct advice", {
  d <- expand.grid(Unit = paste0("private-", 1:4), Task = 1:2, Judge = 1:2)
  d$Score <- rep(0:1, 8)
  d[["Column B"]] <- rep(c(1, 1, 2, 2), 4)
  d$Label <- 3L - d$Task
  facets <- c("Task", "Judge", "Column B", "Label")
  x <- viewer_effects(d, facets)
  expect_identical(names(x), c("Findings", "Effects", "Evidence", "Action"))
  expect_identical(x$Effects[x$Findings == "Nested levels"], "Unit + Column B")
  expect_match(x$Evidence[1], "4 Unit levels.*2 Column B levels")
  expect_identical(x$Effects[x$Findings == "One-to-one confounding"], "Task + Label")
  expect_false(any(grepl("private-", unlist(x))))
  expect_identical(x, viewer_effects(d[16:1, ], facets, model = "PCM", step_facet = "Task"))

  d$Response <- paste(d$Unit, d$Task)
  y <- viewer_effects(d, c("Response", "Judge"))
  expect_identical(y$Effects, "Unit + Response")
  expect_match(y$Action, "response ID")
})

test_that("a disconnected pair can occur inside a connected design", {
  d <- expand.grid(Unit = 1:4, Mark = 1:2, Task = 1:2)
  d$Mark <- d$Mark + 2L * (d$Unit > 2L)
  d$Score <- rep(0:1, 8)
  links <- check_mfrm_connectivity(d, "Unit", c("Mark", "Task"), "Score", design_rank = TRUE)
  expect_true(links$connected)
  expect_equal(links$design_rank$deficit, 1L)
  x <- identification$viewer_identification(d, "Unit", c("Mark", "Task"), links$design_rank)
  expect_identical(x$Findings, "Disconnected groups")
  expect_identical(x$Effects, "Unit + Mark")
  expect_match(x$Evidence, "2 groups")
})

test_that("full rank and a single shared level can coexist", {
  d <- data.frame(Unit = c(1, 1, 2, 3), Judge = c(1, 2, 1, 2), Score = 0:1)
  x <- viewer_effects(d, "Judge")
  expect_identical(x$Findings, c("Full location rank", "Single shared level"))
  expect_match(x$Evidence[2], "one Unit level")
  more <- rbind(d, transform(d[1:2, ], Unit = 4))
  expect_identical(viewer_effects(more, "Judge")$Findings, "Full location rank")
})

test_that("the downloaded function isolates a joint dependence and ignores unrelated effects", {
  d <- expand.grid(Unit = 1:4, A = 1:2, B = 1:2)
  d$C <- d$A + d$B
  d$Score <- rep(0:1, 8)
  facets <- c("A", "B", "C")
  links <- check_mfrm_connectivity(d, "Unit", facets, "Score", design_rank = TRUE)
  design <- stats::model.matrix(~ factor(Unit) + factor(A) + factor(B) + factor(C), d)
  expect_equal(qr(design)$rank, ncol(design) - 1L)
  expect_equal(links$design_rank$rank, qr(design)$rank)
  f <- eval(parse(text = deparse(identification$viewer_identification)), envir = baseenv())
  x <- f(rbind(d, d), "Unit", facets, links$design_rank)
  expect_identical(x$Effects[x$Findings == "Joint linear dependence"], "A + B + C")
  expect_identical(x, viewer_effects(d, facets))

  # The largest block (now C) participates, while Label duplicates A.
  d <- transform(d[d$Unit == 1, ], Unit = C, Label = A, Score = A - 1L)
  y <- viewer_effects(d, c("A", "B", "Label"))
  expect_identical(y$Effects[y$Findings == "Joint linear dependence"], "Unit + A + B")
  expect_identical(y$Effects[y$Findings == "One-to-one confounding"], "A + Label")
})

test_that("a model or size limit is distinct from a confirmed rank deficit", {
  small <- data.frame(Unit = 1:4, Judge = c(1, 1, 2, 2), Score = 0:1)
  fixed <- data.frame(Facet = "Judge", Level = "1", Anchor = 0)
  expect_identical(viewer_effects(small, "Judge", anchors = fixed)$Findings,
                   "Conditional location rank")
  n <- 3000L
  d <- data.frame(Unit = rep(seq_len(n), 2), Task = c(seq_len(n), 2:n, 1L),
                  Form = rep(1:3, length.out = 2 * n), Score = 0:1)
  x <- viewer_effects(d, c("Task", "Form"))
  expect_identical(x$Findings, "Location rank not assessed")
  expect_match(x$Evidence, "size limit")
  d <- expand.grid(Unit = seq_len(n), A = 1:2, B = 1:2)
  d$C <- d$A + d$B
  d$Score <- rep(0:1, 2 * n)
  y <- viewer_effects(d, c("A", "B", "C"))
  expect_identical(y$Effects[y$Findings == "Joint linear dependence"], "A + B + C")
  z <- viewer_effects(d[d$Unit <= 3, ], c("A", "B", "C"), model = "GPCM", step_facet = "A")
  expect_identical(z$Findings, "Location rank not assessed")
  expect_match(z$Evidence, "RSM and PCM")
})
