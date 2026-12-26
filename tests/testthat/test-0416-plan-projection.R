test_that("explicit cells project the fitted components, independently of labels", {
  d <- load_mfrmr_data("example_core")
  one <- subset(d, Criterion == "Content")
  plans <- lapply(1:4, function(k) expand.grid(Person = LETTERS[1:4], Rater = seq_len(k)))
  for (method in c("anova", "minque0", "urgenova", "reml")) {
    g <- mfrm_g_study(one, "Score", facets = c(Personnel = "Rater"), method = method)
    v <- g$variance_components$Estimate
    z <- mfrm_d_study(g, plan = plans)
    expect_equal(z$RelErrorVar, v[3] / (1:4))
    expect_equal(z$AbsErrorVar, (v[2] + v[3]) / (1:4))
    expect_equal(z$PairG, z$G)
    expect_equal(mfrm_d_study(g, plan = transform(plans[[2]], Residual = Rater, Personnel = Person))$G,
                 z$G[2])
    g <- mfrm_g_study(d, "Score", facets = c("Rater", "Criterion"), method = method)
    v <- g$variance_components$Estimate
    pl <- expand.grid(Person = LETTERS[1:3], Rater = 1:2, Criterion = 1:3)
    z <- mfrm_d_study(g, plan = pl)
    expect_equal(z$RelErrorVar, v[4]/2 + v[5]/3 + v[7]/6)
    expect_equal(z$AbsErrorVar - z$RelErrorVar, v[2]/2 + v[3]/3 + v[6]/6)
    # Without separate replication, duplicating every row adds no new cell.
    expect_equal(mfrm_d_study(g, plan = rbind(pl, pl))$G, z$G)
    g <- mfrm_g_study(d, "Score", facets = c("Rater", "Criterion"), method = method,
                      facet_roles = c(Rater = "random", Criterion = "fixed"))
    grid <- mfrm_d_study(g, data.frame(Rater = 2L))
    pl <- expand.grid(Person = LETTERS[1:2], Rater = 1:2, Criterion = unique(d$Criterion))
    z <- mfrm_d_study(g, plan = pl)
    cc <- if (is.data.frame(grid)) grid else grid$coefficients
    expect_equal(z$G, cc$G[1])
    expect_equal(z$Phi, cc$Phi[1])
    if (method != "reml") {
      expect_equal(mfrm_d_study(g, plan = plans[[2]][1:8, ])$MeanRatingsPerPerson, 8)
      expect_error(mfrm_d_study(g, plan = pl[-1, ]), "fixed-level")
    }
  }
})

test_that("PairG agrees with direct raw differences under partial sharing", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  g <- mfrm_g_study(d, "Score", facets = "Rater")
  v <- g$variance_components$Estimate
  pl <- data.frame(Person = c("a.b","a.b","a","a","x","z","z","z"),
                   Rater = c("c","r","b.c","r","s","s","c","r"),
                   Weight = c(1,3,3,2,1,3,1,1))
  out <- mfrm_d_study(g, plan = pl)
  # Compute the variance of each score difference using the full rating
  # covariance, including shared raters and unequal normalized weights.
  A <- t(model.matrix(~ 0 + factor(Person), pl) * pl$Weight)
  A <- A / rowSums(A)
  V <- v[2] * outer(pl$Rater, pl$Rater, "==") + v[3] * diag(nrow(pl))
  delta <- combn(seq_len(nrow(A)), 2, function(i) {
    a <- A[i[1], ] - A[i[2], ]
    drop(a %*% V %*% a)
  })
  expect_equal(out$PairErrorVar, mean(delta)/2)
  expect_equal(out$PairG, v[1]/(v[1] + mean(delta)/2))
  expect_equal(out$PairGStatus, "Available")
  expect_equal(mfrm_d_study(g, plan = pl[8:1, ])$PairG, out$PairG)
  z <- mfrm_d_study(g, plan = data.frame(Person = 1:3, Rater = 1:3))
  expect_equal(z$PairG, z$Phi)
  expect_gt(z$G, z$PairG)
  z <- mfrm_d_study(g, plan = pl[1:2, ])
  expect_true(is.na(z$PairG) && is.na(z$PairErrorVar) && is.finite(z$G))
  expect_match(z$PairGStatus, "two people")
  for (w in list(factor(pl$Weight), as.character(pl$Weight), rep(TRUE, 8),
                 matrix(1, 8), rep(Inf, 8), rep(NA_real_, 8), rep(0, 8), rep(-1, 8))) {
    bad <- pl
    bad$Weight <- w
    expect_error(mfrm_d_study(g, plan = bad), "Weight")
  }
  expect_error(mfrm_d_study(g, plan = pl, weights = factor(3)), "weights")
  expect_error(mfrm_d_study(g, data.frame(Rater = 2), plan = pl), "either")
})

test_that("nested levels and independent replicate errors have distinct multipliers", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  d$Panel <- rep(c("A", "B"), each = 2)[as.integer(factor(d$Rater))]
  g <- mfrm_g_study(d, "Score", facets = c(judge = "Rater", team = "Panel"),
                    nesting = c(judge = "team"))
  v <- g$variance_components$Estimate
  z <- mfrm_d_study(g, plan = expand.grid(Person = 1:3, Panel = 1:2, Rater = 1:3))
  expect_equal(z$RelErrorVar, v[4]/2 + v[5]/6)
  expect_equal(z$AbsErrorVar - z$RelErrorVar, v[2]/2 + v[3]/6)
  for (method in c("urgenova", "reml")) {
    d2 <- rbind(d, transform(d, Score = Score + sin(seq_len(nrow(d)))))
    g <- mfrm_g_study(d2, "Score", facets = "Rater", method = method)
    v <- g$variance_components$Estimate
    pl <- expand.grid(Person = 1:3, Rater = 1:2)
    z <- mfrm_d_study(g, plan = rbind(pl, pl))
    expect_equal(z$RelErrorVar, v[3]/2 + v[4]/4)
    expect_equal(z$AbsErrorVar - z$RelErrorVar, v[2]/2)
    expect_error(mfrm_d_study(g, weights = factor(2)), "weights")
    expect_true(any(grepl("PairG", attr(plot(g, draw = FALSE), "mfrm_notes"))))
  }
})

test_that("all workflow planning views explain which comparison needs assignments", {
  core <- load_mfrmr_data("example_core")
  f <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))$fit
  wf <- mfrm_workflow(core, "Person", c("Rater", "Criterion"), "Score", fit = f)
  wf <- step_mfrm_gtheory(wf, d_study_grid = expand.grid(Rater = 1:3, Criterion = 2:4))
  for (type in c("dstudy", "dstudy_frontier", "gstudy")) {
    p <- plot(wf, type, draw = FALSE, show_notes = TRUE)
    expect_true(any(grepl("PairG", attr(p, "mfrm_notes"))))
  }
  for (p in list(plot(wf, "dstudy", draw = FALSE), plot(wf$gtheory))) {
    expect_identical(p$theme$legend.box, "vertical")
    expect_identical(unname(p$scales$get_scales("colour")$labels), as.character(2:4))
  }
  expect_match(render_mfrm_report(wf), "PairG")
})
