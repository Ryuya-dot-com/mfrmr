test_that("WLE maximizes weighted likelihood and withholds tied modes", {
  score <- function(b, y) {
    a <- data.frame(Facet = "Item", Level = LETTERS[seq_along(b)], Anchor = b)
    d <- expand.grid(Person = 1:20, Item = a$Level, stringsAsFactors = FALSE)
    d$Score <- rep(y, each = 20)
    f <- fit_mfrm(d, "Person", "Item", "Score", method = "JML", anchors = a,
                  rating_min = 0, rating_max = 1)
    z <- transform(d[d$Person == 1, ], Person = 101)
    wb <- score_mfrm_bundle(mfrm_calibration_bundle(f, "fixed"), z, cut_scores = 0)$scores
    direct <- predict(f, z, type = "wle")
    expect_equal(direct$Estimate, wb$Estimate)
    expect_identical(direct$Status, wb$Status)
    totals <- mfrmr:::.mfrm_plan_decisions(f, z["Item"], 0, NULL)
    expect_equal(totals$Category[totals$SumScore == sum(y)], wb$Category)
    wb
  }
  b <- c(-3.5, -3, 2, 4)
  y <- c(1, 1, 0, 0)
  obj <- function(t) {
    p <- plogis(t - b)
    sum(dbinom(y, 1, p, log = TRUE)) + .5 * log(sum(p * (1 - p)))
  }
  best <- optimize(obj, c(-5, 0), maximum = TRUE, tol = 1e-9)
  expect_gt(best$objective, optimize(obj, c(0, 5), maximum = TRUE)$objective)
  w <- score(b, y)
  expect_equal(w$Estimate, best$maximum, tolerance = 1e-6)
  expect_equal(w$Category, 1L)
  expect_equal(score(b + 30, y)$Estimate, best$maximum + 30, tolerance = 1e-7)
  tie <- score(c(-4, 4), c(1, 0))
  expect_identical(tie$Status, "multiple_maxima")
  expect_true(all(is.na(tie[c("Estimate", "SE", "Category")])))
})

decision_testlet <- function(label) {
  set.seed(231)
  r <- c("a", label, "z")
  x <- expand.grid(Person = 1:80, R = r, Task = c("b:c", "c"), stringsAsFactors = FALSE)
  eta <- rnorm(80)[x$Person] + ifelse(x$Task == "c", 1, -1) * c(1.5, 1, -2.5)[match(x$R, r)]
  x$Score <- rbinom(nrow(x), 1, plogis(eta))
  x$W <- 1
  fit_mfrm_testlet(x, person = "Person", testlet = "Task", facets = c("R", "Task"),
    score = "Score", weight = "W", facet_interactions = list(c("R", "Task")),
    fixed_person_variance = 1, fixed_testlet_variance = .25, fixed_population_mean = 0,
    rating_min = 0, rating_max = 1)
}

test_that("testlet interaction lookups preserve the pair under relabelling", {
  compare <- function(label) {
    g <- decision_testlet(label)
    z <- data.frame(Person = 101L, R = label, Task = "c", Score = 1L, W = 1)
    plan <- z[c("R", "Task")]
    s <- score_mfrm_bundle(mfrm_calibration_bundle(g, "task"), z, cut_scores = .4)$scores
    p <- predict(g, z, type = "person")
    expect_equal(p$Estimate, s$Estimate)
    expect_equal(s$Category, 1L)
    expect_identical(anyDuplicated(g$interactions$Cell), 0L)
    reversed <- g
    reversed$interactions <- g$interactions[rev(seq_len(nrow(g$interactions))), ]
    expect_equal(predict(reversed, z, type = "person"), p)
    # A cell sharing a display label with an observed cell must still be blocked.
    masked <- g
    j <- which(g$interactions$LevelA == label & g$interactions$LevelB == "c")
    masked$prep$interaction_meta[[1]]$policy <- "observed_cells"
    masked$prep$interaction_meta[[1]]$observed_cells[j] <- FALSE
    expect_error(predict(masked, z, type = "person"), "unobserved interaction")
    fair <- predict(g, z, type = "fair_score", reference_plan = plan)
    tp <- mfrmr:::.mfrm_testlet_plan_parameters(g, plan)
    list(eap = s$Estimate, category = s$Category, fair = fair$Estimate,
         pmf = mfrmr:::.mfrm_testlet_classification_point(.3, tp, 1, 0)$pmf,
         fitted = unname(fitted(g)), ll = as.numeric(logLik(g)))
  }
  expect_equal(compare("a:b"), compare("ab"), tolerance = 1e-6)
})

test_that("designated anchors stay fixed when a nuisance level falls below min_obs", {
  d <- expand.grid(Person = 1:200, Item = c("A", "B", "C"), stringsAsFactors = FALSE)
  d$Group <- ifelse(d$Person <= 100, "G1", "G2")
  d$Score <- with(d, ifelse(Item == "A", Person %% 2, ifelse(Item == "B",
    ifelse(Person %% 10 < 8, Person %% 2, 1 - Person %% 2),
    as.numeric((Person - 1) %% 100 < ifelse(Group == "G1", 90, 10)))))
  d <- subset(d, Item != "C" | Person %% 100 != 0)
  three <- rbind(d, transform(subset(d, Group == "G2"), Person = Person + 100, Group = "G3"))
  for (dat in list(d, three)) {
    fit <- fit_mfrm(dat, "Person", "Item", "Score", method = "CML", rating_min = 0, rating_max = 1)
    for (method in c("cml_lrt", "mml_lrt")) {
      check <- function(n, calibration = fit, hold = FALSE) {
        tab <- analyze_dff(calibration, "Item", "Group", method = method, anchor_levels = "A", min_obs = n)$table
        expect_equal("C" %in% tab$Level, n == 99)
        target <- tab[tab$Level == "B", ]
        if (hold) {
          expect_identical(target$InferenceReason, "below_informative_min_obs")
          expect_identical(target$InferenceStatus, "review_required")
          expect_true(is.na(target$Flagged) && is.na(target$pValue))
        } else {
          expect_identical(target$InferenceStatus, "ready")
          expect_false(target$Flagged)
          expect_gt(target$pValue, .999)
        }
        if ("Contrast" %in% names(target)) target$Contrast else target$MaxAbsContrast
      }
      # Among the original 100 people per group only 60 have non-extreme totals.
      hold <- method == "cml_lrt"
      expect_equal(check(99, hold = hold), check(100, hold = hold), tolerance = 1e-7)
      if (hold) {
        # D makes every total informative without changing A, B or C.
        all_info <- rbind(dat, transform(subset(dat, Item == "A"), Item = "D", Score = 1 - Score))
        control <- fit_mfrm(all_info, "Person", "Item", "Score", method = "CML",
                            rating_min = 0, rating_max = 1)
        expect_equal(check(99, control), check(100, control), tolerance = 1e-7)
      }
    }
  }
})

test_that("decision denominators retain identifiable people without usable rows", {
  g <- decision_testlet("ab")
  z <- data.frame(Person = 101L, R = "ab", Task = "c", Score = 1L, W = 1)
  d <- rbind(z, transform(z, Person = 102L, Score = NA_integer_),
             transform(z, Person = 103L, Task = NA_character_))
  dec <- predict(g, d, type = "decision", cut_scores = 0)
  s <- attr(dec, "summary")
  expect_equal(c(s$DecisionEligible, s$PendingCount), c(1, 2))
  expect_equal(dec$Person, as.character(d$Person))
  expect_equal(dec$ObsCount, c(1, 0, 0))
  b <- mfrm_calibration_bundle(g, "roster")
  expect_identical(dec$Status, score_mfrm_bundle(b, d)$scores$Status)
  expect_equal(s$PassRatePct, 100)
  expect_true(all(is.na(dec[-1, c("Estimate", "SD", "Category", "Decision", "PassProb")])))
  empty <- rbind(d[-1, ], transform(z, W = 0), transform(z, Person = NA_integer_))
  pending <- predict(g, empty, type = "decision", cut_scores = c(-1, 0))
  expect_equal(attr(pending, "summary")$PendingCount, c(3L, 3L))
  expect_true(all(is.na(attr(pending, "summary")$PassRatePct)))
  expect_true(all(pending$Status == "no_usable_ratings"))
  expect_equal(sort(pending$Person), sort(score_mfrm_bundle(b, empty)$scores$Person))
  mixed <- predict(g, rbind(empty, z), type = "person")
  expect_equal(mixed$Person, c("102", "103", "101"))
  expect_equal(mixed$ObsCount, c(0, 0, 1))
  expect_equal(mixed$Estimate[3], dec$Estimate[1])
})

test_that("sandwich inference is invariant to stochastic common shifts", {
  sw <- mfrmr:::.mfrm_dff_sandwich_omnibus
  for (n in list(c(8, 60), c(8, 60, 20))) {
    k <- length(n)
    b <- c(-.435, .435, .1)[seq_len(k)]
    V <- diag(c(.12, .025, .04)[seq_len(k)])
    orig <- sw(b, V, n, sum(n))
    expect_true(is.finite(orig$p))
    for (A in list(diag(k) - .45, diag(k) - 1/k, diag(k) + outer(rep(1,k), seq_len(k)/10))) {
      expect_equal(sw(drop(A %*% b), A %*% V %*% t(A), n, sum(n)), orig, tolerance = 1e-10)
    }
    expect_equal(sw(b + 10, V + 2, n, sum(n)), orig, tolerance = 1e-10)
  }
})

test_that("cluster influence contrasts give the same Wald statistic before aggregation", {
  sw <- mfrmr:::.mfrm_dff_sandwich_omnibus
  set.seed(41415)
  for (shared in c(FALSE, TRUE)) {
    n <- c(8L, 15L, 20L)
    ids <- if (shared) lapply(n, seq_len) else split(seq_len(sum(n)), rep(1:3, n))
    psi <- matrix(0, max(unlist(ids)), 3L)
    for (g in 1:3) psi[ids[[g]], g] <- scale(rnorm(n[g]), scale = FALSE) / n[g]
    beta <- c(.15, -.25, .4)
    test <- sw(beta, crossprod(psi), n, nrow(psi))
    for (ref in 1:3) {
      contrast <- sweep(diag(3)[-ref, ], 2, diag(3)[ref, ])
      d <- contrast %*% beta
      meat <- crossprod(psi %*% t(contrast)) * 8 / 7
      w <- drop(crossprod(d, solve(meat, d)))
      expect_equal(test$stat, w, tolerance = 1e-10)
      expect_equal(test$p, pf(w * 6 / 14, 2, 6, lower.tail = FALSE), tolerance = 1e-10)
    }
  }
  expect_true(is.na(sw(c(0, 1, 2), diag(3), c(2, 8, 8), 18)$p))
  tab <- data.frame(Level = "B", SandwichP = NA_real_, SandwichFlagged = NA, Flagged = TRUE)
  update <- mfrmr:::.mfrm_dff_next_purify_set(tab, character(), c("A", "B"), "", 0L, TRUE)
  expect_false(update$converged)
  expect_length(update$D_next, 0L)
})
