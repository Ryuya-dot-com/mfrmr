test_that("missing interaction cells do not acquire scores when a rater is renamed", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  missing <- d$Rater == "R01" & d$Criterion == "Content"
  for (model in c("PCM", "GPCM")) for (method in c("JML", if (model == "PCM") "CML" else "MML")) {
    check <- function(id) {
      x <- d
      x$Rater[x$Rater == "R01"] <- id
      train <- x[!missing, ]
      f <- suppressWarnings(fit_mfrm(train, "Person", fs, "Score", model = model, method = method,
        step_facet = "Criterion", slope_facet = if (model == "GPCM") "Criterion",
        facet_interactions = fs))
      expect_false(summary(f)$readiness$ready)
      expect_true(all(is.na(f$person$FairM)))
      expect_warning(y <- predict(f, x[c("Person", fs)]), "48 prediction rows withheld")
      expect_true(all(is.na(y[missing])))
      expect_true(all(is.finite(y[!missing])))
      expect_equal(unname(y[!missing]), unname(predict(f)), tolerance = 1e-7)
      dec <- .tidymfrm_cut_decisions(f, c(2.55, 3))
      expect_true(all(dec$PassAvailable == 0L & is.na(dec$PassCount)))
      if (model == "GPCM") {
        tab <- mfrm_contrasts(f, list(exposed = setNames(c(1,-1), c(id,"R02")),
                                       other = c(R03 = 1,R04 = -1)), "Rater")$estimates
        expect_identical(tab$Status[1], "unidentified_contrast")
        expect_true(is.na(tab$Estimate[1]) && is.na(tab$SE[1]))
        expect_false(tab$Status[2] == "unidentified_contrast")
        expect_true(all(is.na(f$interactions$pValue)))
        if (method == "MML") expect_true(all(is.na(predict(f, type = "eap")$Estimate)))
        f$boundary_audit <- list(audit_version = 4L, status = "not_detected_sufficient_test", detected = FALSE)
        f$conditional_location_rank <- list(rank = 15L, columns = 15L)
        f$person$FairM <- 2.6
        f <- unserialize(serialize(f, NULL))
        expect_false(summary(f)$readiness$ready)
        expect_warning(fair <- predict(f, type = "fair"), "48 Fair averages withheld")
        expect_true(all(is.na(fair)))
      }
      if (model == "PCM") {
        tab <- mfrm_contrasts(f, list(exposed = setNames(c(1,-1), c(id,"R02")),
                                       other = c(R03 = 1,R04 = -1)), "Rater")$estimates
        expect_identical(tab$Status, c("unidentified_contrast", "provided"))
        expect_true(is.finite(tab$SE[2]))
      }
      y
    }
    expect_equal(check("R01"), check("X01"), tolerance = 1e-6)
  }
})

test_that("CML intervals for linked raters agree with exhaustive pattern information", {
  # Leave A-X out. At zero parameters each pattern has equal mass given
  # its total. Enumerate responses independently of the conditional solver.
  grid <- expand.grid(Rater = c("A","B","C"), Criterion = c("X","Y"), stringsAsFactors = FALSE)[-1, ]
  patterns <- as.matrix(expand.grid(rep(list(0:2), 5L)))
  patterns <- patterns[rowSums(patterns) %in% 1:9, ]
  d <- grid[rep(seq_len(5L), nrow(patterns)), ]
  d$Person <- rep(seq_len(nrow(patterns)), each = 5)
  d$Score <- as.integer(t(patterns))
  for (model in c("RSM","PCM")) {
    fs <- c("Rater","Criterion")
    f <- fit_mfrm(d, "Person", fs, "Score", method = "CML", model = model,
                  step_facet = if (model == "PCM") "Criterion", facet_interactions = fs)
    tab <- mfrm_contrasts(f, list(linked = c(B=1,C=-1), missing = c(A=1,B=-1)), "Rater")$estimates
    # Independent cell logits, A-Y as reference, plus middle-category counts.
    groups <- if (model == "PCM") grid$Criterion else rep("all", 5L)
    mid <- sapply(unique(groups), function(g) rowSums(patterns[, groups == g, drop = FALSE] == 1))
    X <- cbind(patterns[, -3], mid)
    within <- X - apply(X, 2, function(x) ave(x, rowSums(patterns)))
    target <- c(-.5, .5, -.5, .5, rep(0, ncol(mid)))
    se <- sqrt(drop(crossprod(target, solve(crossprod(within), target))))
    expect_identical(tab$Status, c("provided", "unidentified_contrast"))
    expect_equal(tab$Estimate[1], 0, tolerance = 1e-8)
    expect_equal(tab$SE[1], se, tolerance = 1e-8)
  }
})

test_that("adjustment cannot tie endpoints or cross an adjacent attainable score", {
  d <- load_mfrmr_data("example_core")
  i <- d$Person %in% c("P001", "P002")
  fit <- function(x) fit_mfrm(d, "Person", c("Rater","Criterion"), "Score", method = "JML", xtreme = x)
  d$Score[i] <- 1
  d$Score[which(d$Person == "P002")[1L]] <- 2
  expect_error(fit(1.1), "tie or reverse")
  expect_gt(diff(fit(.3)$person$FairM[1:2]), 0)
  d$Score <- as.integer(d$Score >= 3)
  d <- d[!i | (d$Rater == "R01" & d$Criterion == "Content"), ]
  d$Score[d$Person == "P002"] <- 1
  for (x in c(.5, .75)) expect_error(fit(x), "tie or reverse")
  f <- fit(.3)
  expect_gt(diff(f$person$FairM[1:2]), 0)
  f$encoding$checked_extreme_order <- NULL
  expect_error(predict(f), "Refit.*xtreme = 0")
})

test_that("compact blocks preserve trial IDs, input and solver failures and omissions", {
  d <- load_mfrmr_data("example_core")
  y <- matrix(d$Score, nrow(d), 19L, dimnames = list(NULL, paste0("trial", 1:19)))
  y[d$Person == "P001", 9] <- 1
  run <- function(keep, policy) suppressWarnings(mfrm_batch_fit(d, "Person", c("Rater", "Criterion"),
    "Score", method = "JML", score_matrix = y, xtreme = 1, return_fits = keep,
    on_error = policy, rating_min = 1, rating_max = 4, threads = 2L))
  for (policy in c("stop", "record")) {
    if (policy == "record") {
      y[1, 3] <- 1.5
      y[2, 19] <- NA
    }
    full <- run(TRUE, policy)
    short <- run(FALSE, policy)
    expected <- attr(full, "status")
    expect_identical(names(short), names(expected))
    for (column in names(short)) expect_identical(short[[column]], expected[[column]])
    expect_identical(attr(short, "errors"), attr(full, "errors"))
    expect_identical(short$FailedStage[9], "estimation")
    if (policy == "record") {
      expect_identical(short$FailedStage[3], "input")
      expect_equal(attr(short, "row_events")$trial19$InputRow, 2L)
    }
  }
})
