test_that("mixed known and free essay locations match an independent ordinal likelihood", {
  scores <- matrix(c(2,2, 0,0, 0,1, 2,1, 0,2, 1,1, 1,2, 2,0, 0,0), ncol = 2, byrow = TRUE)
  d <- data.frame(Essay = rep(letters[1:9], each = 2), Rater = rep(c("A","B"), 9),
                  Score = as.vector(t(scores)))
  anchors <- data.frame(Facet = "Person", Level = letters[1:4], Anchor = c(1.2, -1.4, -.7, .4))
  for (model in c("RSM", "PCM")) {
    fit <- fit_mfrm(d, "Essay", "Rater", "Score", model = model, method = "JML",
                    step_facet = if (model == "PCM") "Rater", anchors = anchors)
    # Free parameters: two rater locations, four interior essay locations and
    # one centered threshold pair per ladder. The last, unanchored essay is extreme.
    nstep <- if (model == "PCM") 2L else 1L
    nll <- function(x) {
      theta <- c(anchors$Anchor, x[3:6])
      step <- rep_len(x[6L + seq_len(nstep)], 2L)
      eta <- outer(theta, x[1:2], "-")
      y <- scores[1:8, ]
      middle <- sweep(eta, 2, step, "-")
      sum(log(1 + exp(middle) + exp(2*eta)) - (y == 1)*middle - (y == 2)*2*eta)
    }
    gradient <- function(x) {
      eta <- outer(c(anchors$Anchor, x[3:6]), x[1:2], "-")
      middle <- exp(sweep(eta, 2, rep_len(x[6L + seq_len(nstep)], 2L), "-"))
      high <- exp(2 * eta)
      den <- 1 + middle + high
      residual <- (middle + 2 * high) / den - scores[1:8, ]
      gstep <- colSums((scores[1:8, ] == 1) - middle / den)
      c(-colSums(residual), rowSums(residual)[5:8], if (nstep == 1L) sum(gstep) else gstep)
    }
    par <- numeric(6L + nstep)
    for (iter in seq_len(15)) {
      info <- stats::optimHess(par, nll, gradient, control = list(ndeps = rep(1e-5, length(par))))
      score <- gradient(par)
      if (max(abs(score)) < 1e-11) break
      par <- par - drop(solve(info, score))
    }
    expect_lt(max(abs(score)), 1e-11)
    V <- solve(info)[1:2, 1:2]
    diff_se <- sqrt(V[1,1] + V[2,2] - 2*V[1,2])
    ct <- mfrm_contrasts(fit, list(B_minus_A = c(A = -1, B = 1)), "Rater")$estimates
    expect_true(fit$readiness$ready)
    expect_equal(fit$n_free_par, length(par))
    expect_equal(as.numeric(logLik(fit)), -nll(par), tolerance = 1e-9)
    expect_equal(fit$facets$Estimate, par[1:2], tolerance = 1e-8)
    expect_equal(fit$person$Estimate[1:8], c(anchors$Anchor, par[3:6]), tolerance = 1e-8)
    expect_equal(unname(vcov(fit, facet = "Rater")), V, tolerance = 1e-8)
    expect_equal(ct$SE, diff_se, tolerance = 1e-8)
    expect_identical(ct$Status, "provided")
    expect_equal(fit$person$ScoreMethod[1:4], rep("fixed_anchor", 4))
    expect_true(all(is.na(fit$person$ModelSE[1:4])))
    expect_equal(fit$person$Estimate[9], -Inf)
    ci <- confint(fit, component = "person")
    expect_equal(unname(attr(ci, "reason_code")[rownames(ci)[1:4]]), rep("fixed_by_design", 4))
    persons <- tidy(fit, component = "persons")
    expect_identical(persons$inference_status[1:4], rep("fixed_by_design", 4))
    expect_identical(persons$inference_reason[1:4], rep("fixed_by_design", 4))
    expect_equal(persons$estimate[1:4], anchors$Anchor)
    expect_true(all(is.na(persons[1:4, c("std.error", "conf.low", "conf.high")])))
    expect_identical(persons$inference_reason[9], "extreme_person_score")
    expect_equal(fit$person$ObsCount[1:4], rep(2,4))
    path <- tempfile()
    saveRDS(fit, path)
    restored <- readRDS(path)
    expect_identical(mfrm_contrasts(restored, list(B_minus_A = c(A = -1, B = 1)), "Rater")$estimates, ct)
  }
})

test_that("external benchmarks link disjoint panels and one-sided evidence is withheld", {
  d <- data.frame(Essay = letters[1:8], Rater = rep(c("A", "B"), each = 4),
                  Score = c(0,0,0,1, 0,0,1,1))
  a <- data.frame(Facet = "Essay", Level = d$Essay, Anchor = 0)
  run <- function(d, a) fit_mfrm(d, "Essay", "Rater", "Score", method = "JML",
                                  anchors = a, warn_connectivity = FALSE)
  contrast <- function(fit) mfrm_contrasts(fit, list(B_minus_A = c(A = -1, B = 1)), "Rater")$estimates
  fit <- run(d, a)
  ct <- contrast(fit)
  expect_false(fit$connectivity$connected)
  expect_equal(ct$SharedPersons, 0L)
  expect_identical(ct$LinkBasis, "conditional on fixed abilities")
  expect_equal(ct$Estimate, -log(3), tolerance = 1e-8)
  expect_equal(ct$SE, sqrt(1/(4*.25*.75) + 1/(4*.5*.5)), tolerance = 1e-7)
  sensitivity <- mfrm_anchor_sensitivity(fit, list(B_minus_A = c(A = -1, B = 1)))
  separated <- which(sensitivity$ReleasedID == "d")
  expect_identical(sensitivity$Status[separated], "no_finite_contrast_mle")
  expect_true(is.na(sensitivity$Change[separated]))
  expect_equal(sensitivity$Estimate[which(sensitivity$ReleasedID == "a")], -log(2), tolerance = 1e-8)
  expect_equal(sum(sensitivity$Status == "provided"), 8)
  shift <- run(d[8:1, ], transform(a, Anchor = Anchor + 1.5))
  expect_equal(shift$facets$Estimate, fit$facets$Estimate + 1.5, tolerance = 1e-8)
  expect_equal(contrast(shift)$SE, ct$SE, tolerance = 1e-8)
  sep <- suppressWarnings(run(transform(d, Score = ifelse(Rater == "B", 1, Score)), a))
  expect_identical(contrast(sep)$Status, "no_finite_contrast_mle")
  expect_true(is.na(contrast(sep)$Estimate))
  no_link <- run(d, a[1:4, ])
  expect_identical(contrast(no_link)$Status, "unidentified_contrast")
  third <- data.frame(Essay = letters[9:12], Rater = "C", Score = c(0,1,1,0))
  partial <- run(rbind(d, third), a)
  local <- mfrm_contrasts(partial, list(B_A = c(A = -1, B = 1), C_A = c(A = -1, C = 1)), "Rater")$estimates
  expect_equal(local$Status, c("provided", "unidentified_contrast"))
  expect_equal(local$Estimate[1], ct$Estimate, tolerance = 1e-8)
  result <- mfrm_contrasts(partial, list(B_A = c(A = -1, B = 1), C_A = c(A = -1, C = 1)), "Rater", level = .9)
  expect_equal(summary(result), result$estimates)
  expect_identical(names(coef(result)), c("B_A", "C_A"))
  expect_equal(unname(coef(result)), result$estimates$Estimate)
  expect_identical(vcov(result), result$covariance)
  expect_warning(output <- capture.output(print(result)), class = "mfrm_nonunique_contrast_warning")
  expect_true(any(grepl("unidentified_contrast", output)))
  expect_true(any(grepl("NonuniqueValue", output)))
  bounds <- confint(result)
  expect_equal(unname(bounds[, 1]), result$estimates$Lower)
  expect_identical(attr(bounds, "reason_code"), c(C_A = "unidentified_contrast"))
  expect_equal(unname(confint(result, "B_A", level = .8)[1, ]),
               ct$Estimate + c(-1, 1) * qnorm(.9) * ct$SE)
  expect_equal(confint(result, 2L), confint(result, "C_A"))
  expect_error(confint(result, "missing"), "Select contrasts")
  expect_error(confint(result, 1.5), "Select contrasts")
  expect_error(confint(result, level = 1), "level")
  expect_error(coef(partial, facet_contrasts = list()), "empty")
  expect_error(vcov(partial, facet_contrasts = list()), "empty")
  pp <- tidy(partial, component = "persons")
  expect_true(all(grepl("fixed_by_design", pp$inference_reason[pp$term %in% a$Level])))
  expect_equal(local$SE[1], ct$SE, tolerance = 1e-7)
})

test_that("person anchors survive export, batch calibration and baseline matching", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  base <- fit_mfrm(d, "Person", facets, "Score", method = "JML")
  a <- make_anchor_table(base, facets = character(), include_person = TRUE)
  expect_equal(a$Level, base$person$Person)
  a <- head(a, 3)
  fit <- fit_mfrm(d, "Person", facets, "Score", method = "JML", anchors = a)
  wf <- step_mfrm_measure(mfrm_workflow(d, "Person", facets, "Score"), method = "JML",
                          anchors = a, xtreme = 0)
  expect_equal(wf$fit$facets$Estimate, fit$facets$Estimate)
  expect_equal(.mfrm_displacement_report(fit)$Type, rep("Fixed ability", nrow(a)))
  tab <- .mfrm_table7_elements(fit, c("Estimate","ModelSE","RealSE","FairM","FairZ"))
  expect_identical(tab$InferenceReason[match(a$Level, tab$Level)], rep("fixed_by_design", nrow(a)))
  exported <- make_anchor_table(fit, facets = character(), include_person = TRUE)
  fixed <- exported[match(a$Level, exported$Level), ]
  expect_equal(fixed$Anchor, a$Anchor, tolerance = 1e-12)
  expect_identical(fixed$Facet, a$Facet)
  bat <- mfrm_batch_fit(d, "Person", facets, "Score", method = "JML", anchors = a,
                        score_matrix = cbind(d$Score,d$Score), return_fits = TRUE)
  expect_equal(bat[[2]]$person, fit$person)
  only <- anchor_to_baseline(d, base, "Person", facets, "Score", method = "JML",
                             anchor_facets = character(), include_person = TRUE)
  expect_equal(only$fit$person$Estimate, base$person$Estimate)
  expect_equal(only$fit$facets$Estimate, base$facets$Estimate, tolerance = 1e-7)
  for (method in c("CML", "JML_jeffreys"))
    expect_error(fit_mfrm(d, "Person", facets, "Score", method = method, anchors = a), "ordinary RSM/PCM JML or MML")
  expect_error(fit_mfrm(d, "Person", facets, "Score", model = "GMFRM", step_facet = "Criterion",
                        slope_facet = "Rater", method = "JML", anchors = a), "ordinary RSM/PCM JML or MML")
  expect_error(fit_mfrm(d, "Person", facets, "Score", model = "GMFRM", step_facet = "Criterion",
                        slope_facet = "Rater", method = "MML", anchors = a), "ordinary RSM/PCM JML or MML")
  expect_error(fit_mfrm(d, "Person", facets, "Score", method = "JML", anchors = transform(a, Level="absent", Anchor=1)), "Unmatched anchor")
  expect_error(fit_mfrm(d, "Person", facets, "Score", method = "JML", anchors = rbind(a,transform(a,Anchor=Anchor+1))), "Conflicting duplicate")
})

test_that("benchmark sensitivity reproduces explicit refits on the same ratings", {
  d <- load_mfrmr_data("example_core")
  d$Essay <- as.character(d$Person)
  d$Person <- as.character(d$Rater)
  # The first essay and a rater share an ID; only the essay may be released.
  d$Essay[d$Essay == "P001"] <- "R01"
  a <- data.frame(Facet = c("Essay", "Essay", "Person"), Level = c("R01", "P002", "R01"),
                  Anchor = c(-1, 1, 0.4))
  weights <- list(forward = c(R01 = -1, R02 = 1), reverse = c(R01 = 1, R02 = -1))
  for (model in c("RSM", "PCM")) {
    fit <- function(anchors) fit_mfrm(d, "Essay", c("Person", "Criterion"), "Score",
      model = model, method = "JML", step_facet = if (model == "PCM") "Criterion",
      anchors = anchors, xtreme = 0.3)
    original <- fit(a)
    path <- tempfile()
    saveRDS(original, path)
    x <- mfrm_anchor_sensitivity(readRDS(path), weights, "Person", level = 0.90)
    expect_equal(nrow(x), 6L)
    expect_equal(x$RemainingAnchors, rep(c(2L, 1L, 1L), each = 2))
    expect_true(all(x$RetainedRows == nrow(d)))
    baseline <- x[is.na(x$ReleasedID), ]
    expect_equal(baseline$Change, c(0, 0))
    cols <- c("Contrast", "Status", "Estimate", "SE", "Lower", "Upper")
    for (i in 1:2) {
      ref <- mfrm_contrasts(fit(a[-i, ]), weights, "Person", level = 0.90)$estimates
      row <- which(x$ReleasedID == a$Level[i])
      expect_equal(as.list(x[row, cols]), as.list(ref[cols]), tolerance = 1e-8)
      expect_equal(x$Change[row], ref$Estimate - baseline$Estimate, tolerance = 1e-8)
      expect_equal(x$AnchorTheta[row], rep(a$Anchor[i], 2))
    }
  }
})

test_that("benchmark sensitivity distinguishes loss of a link from loss of the origin", {
  d <- data.frame(Essay = rep(c("a", "b", "c"), each = 2),
                  Rater = rep(c("A", "A", "B"), each = 2), Score = rep(0:1, 3))
  a <- data.frame(Facet = "Essay", Level = c("a", "b", "c"), Anchor = c(0, 0, 0))
  w <- list(B_A = c(A = -1, B = 1))
  f <- fit_mfrm(d, "Essay", "Rater", "Score", method = "JML", anchors = a,
                repeated_ratings = "independent", warn_connectivity = FALSE)
  x <- mfrm_anchor_sensitivity(f, w)
  expect_identical(x$Status, c(rep("provided", 3), "unidentified_contrast"))
  expect_true(all(is.na(x[4, c("Estimate", "Change", "SE", "Lower", "Upper")])))
  expect_equal(x$SE[1], sqrt(3))
  expect_equal(x$SE[2:3], c(2, 2))

  d <- load_mfrmr_data("example_core")
  run <- function(a) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML", anchors = a)
  a <- data.frame(Facet = "Person", Level = "P001", Anchor = 1)
  w <- list(B_A = c(R01 = -1, R02 = 1))
  ordinary <- run(NULL)
  x <- mfrm_anchor_sensitivity(run(a), w)
  expect_equal(x$RemainingAnchors, 1:0)
  ref <- mfrm_contrasts(ordinary, w, "Rater")$estimates
  expect_identical(x$Status[2], "provided")
  expect_equal(x$Estimate[2], ref$Estimate, tolerance = 1e-7)
  expect_equal(x$SE[2], ref$SE, tolerance = 1e-7)
  expect_error(mfrm_anchor_sensitivity(ordinary, w), "no fixed person")
})

test_that("MML person anchors match independent Gauss-Hermite likelihood, Hessian, and sandwich SEs", {
  # Pure-R Golub-Welsch normal Gauss-Hermite nodes/weights (independent of C++)
  gh_normal <- function(q) {
    off <- sqrt(seq_len(q - 1L))
    jmat <- matrix(0, q, q)
    jmat[cbind(seq_len(q - 1L), seq_len(q - 1L) + 1L)] <- off
    jmat[cbind(seq_len(q - 1L) + 1L, seq_len(q - 1L))] <- off
    eg <- eigen(jmat, symmetric = TRUE)
    ord <- order(eg$values)
    list(z = eg$values[ord], w = eg$vectors[1L, ord]^2)
  }

  scores <- matrix(c(
    0, 0,  # fixed extreme min
    2, 2,  # fixed extreme max
    0, 1,  # fixed interior
    2, 1,  # fixed interior
    0, 0,
    0, 1,
    1, 0,
    0, 2,
    1, 1,
    1, 1,
    1, 2,
    2, 0,
    2, 1,
    2, 2,
    1, 2,
    0, 2,
    2, 1,
    0, 0,
    2, 2,
    1, 0
  ), ncol = 2, byrow = TRUE)
  d <- data.frame(
    Essay = rep(sprintf("E%02d", seq_len(nrow(scores))), each = 2),
    Rater = rep(c("A", "B"), nrow(scores)),
    Score = as.vector(t(scores)),
    stringsAsFactors = FALSE
  )
  anchors <- data.frame(
    Facet = "Person",
    Level = sprintf("E%02d", 1:4),
    Anchor = c(-1.3, 1.4, -0.5, 0.7),
    stringsAsFactors = FALSE
  )
  q_n <- 21L
  gh <- gh_normal(q_n)
  log_w <- log(gh$w)
  logsumexp <- function(x) {
    m <- max(x)
    m + log(sum(exp(x - m)))
  }

  for (model in c("RSM", "PCM")) {
    for (integ in c("fixed", "adaptive")) {
      fit <- fit_mfrm(
        d, "Essay", "Rater", "Score",
        model = model, method = "MML",
        step_facet = if (model == "PCM") "Rater",
        anchors = anchors,
        control = list(quad_points = q_n, mml_integration = integ)
      )
      expect_true(fit$converged)
      expect_true(fit$readiness$ready)
      expect_equal(fit$population$mode, "estimated")
      expect_identical(fit$encoding$facet_noncenter[1L], 1L)

      n_step <- if (model == "PCM") 2L else 1L
      person_nll_vec <- function(par) {
        b_rater <- par[1:2]
        st <- rep_len(par[2L + seq_len(n_step)], 2L)
        mu <- par[2L + n_step + 1L]
        sig <- exp(par[2L + n_step + 2L])
        th_grid <- mu + sig * gh$z
        out_p <- numeric(nrow(scores))
        for (p in seq_len(nrow(scores))) {
          if (p <= 4L) {
            th <- anchors$Anchor[p]
            ll_p <- 0
            for (r in 1:2) {
              eta <- th - b_rater[r]
              u <- c(0, eta - st[r], 2 * eta)
              ll_p <- ll_p + u[scores[p, r] + 1L] - logsumexp(u)
            }
            out_p[p] <- -ll_p
          } else {
            lp <- log_w
            for (r in 1:2) {
              eta <- th_grid - b_rater[r]
              u0 <- rep(0, q_n)
              u1 <- eta - st[r]
              u2 <- 2 * eta
              mx <- pmax(u0, u1, u2)
              lse <- mx + log(exp(u0 - mx) + exp(u1 - mx) + exp(u2 - mx))
              uy <- switch(scores[p, r] + 1L, u0, u1, u2)
              lp <- lp + (uy - lse)
            }
            out_p[p] <- -logsumexp(lp)
          }
        }
        out_p
      }
      nll_total <- function(par) sum(person_nll_vec(par))

      xi_hat <- unname(fit$xi)
      expect_equal(as.numeric(logLik(fit)), -nll_total(xi_hat), tolerance = 1e-8)

      # Finite-difference gradient at optimum is near zero
      eps <- 1e-6
      grad_r <- numeric(length(xi_hat))
      S_r <- matrix(0, nrow = nrow(scores), ncol = length(xi_hat))
      for (j in seq_along(xi_hat)) {
        xp <- xm <- xi_hat
        xp[j] <- xp[j] + eps
        xm[j] <- xm[j] - eps
        fp <- person_nll_vec(xp)
        fm <- person_nll_vec(xm)
        S_r[, j] <- (fp - fm) / (2 * eps)
        grad_r[j] <- sum(S_r[, j])
      }
      expect_lt(max(abs(grad_r)), 1e-5)
      # Fixed persons contribute identically zero score to population parameters
      expect_equal(S_r[1:4, (2L + n_step + 1L):length(xi_hat)],
                   matrix(0, 4L, 2L), tolerance = 1e-12)

      # Second-order central difference Hessian directly on nll_total (avoids nested FD noise)
      p_dim <- length(xi_hat)
      H_r <- matrix(0, p_dim, p_dim)
      h_hess <- 1e-4
      f0 <- nll_total(xi_hat)
      for (j in seq_len(p_dim)) {
        ep <- em <- xi_hat
        ep[j] <- ep[j] + h_hess
        em[j] <- em[j] - h_hess
        H_r[j, j] <- (nll_total(ep) - 2 * f0 + nll_total(em)) / (h_hess^2)
        if (j < p_dim) {
          for (k in (j + 1L):p_dim) {
            xpp <- xpm <- xmp <- xmm <- xi_hat
            xpp[j] <- xpp[j] + h_hess; xpp[k] <- xpp[k] + h_hess
            xpm[j] <- xpm[j] + h_hess; xpm[k] <- xpm[k] - h_hess
            xmp[j] <- xmp[j] - h_hess; xmp[k] <- xmp[k] + h_hess
            xmm[j] <- xmm[j] - h_hess; xmm[k] <- xmm[k] - h_hess
            val <- (nll_total(xpp) - nll_total(xpm) - nll_total(xmp) + nll_total(xmm)) / (4 * h_hess^2)
            H_r[j, k] <- H_r[k, j] <- val
          }
        }
      }
      V_mod_r <- solve(H_r)
      V_sw_r <- V_mod_r %*% crossprod(S_r) %*% V_mod_r
      expect_equal(unname(vcov(fit, "design", se_type = "model")), V_mod_r, tolerance = 1e-4)
      expect_equal(unname(vcov(fit, "design", se_type = "sandwich")), V_sw_r, tolerance = 1e-4)

      # Fixed-person contract & Dirac-delta posterior fit
      pt <- fit$person
      expect_equal(pt$Estimate[1:4], anchors$Anchor)
      expect_equal(pt$EAP[1:4], anchors$Anchor)
      expect_equal(pt$WLE[1:4], anchors$Anchor)
      expect_true(all(is.na(pt$ModelSE[1:4])))
      expect_true(all(is.na(pt$RealSE[1:4])))
      expect_true(all(is.na(pt$ConditionalSE[1:4])))
      expect_true(all(is.na(pt$PosteriorSD[1:4])))
      expect_true(all(is.na(pt$WLE_SE[1:4])))
      expect_identical(pt$MeasureState[1:4], rep("fixed_anchor", 4L))
      expect_identical(pt$ScoreMethod[1:4], rep("fixed_anchor", 4L))
      expect_identical(pt$WLEStatus[1:4], rep("fixed_anchor", 4L))
      expect_true(all(is.finite(pt$FairM[1:4])))
      expect_equal(pt$PostInfitMnSq[1:4], pt$InfitMnSq[1:4], tolerance = 1e-10)
      expect_equal(pt$PostOutfitMnSq[1:4], pt$OutfitMnSq[1:4], tolerance = 1e-10)
      expect_true(all(is.finite(pt$PostInfitMnSq[5:nrow(scores)])))
      expect_true(all(is.finite(pt$ModelSE[5:nrow(scores)])))

      ci_p <- confint(fit, component = "person")
      expect_true(all(is.na(ci_p[1:4, ])))
      expect_identical(unname(attr(ci_p, "reason_code")[rownames(ci_p)[1:4]]), rep("fixed_by_design", 4L))
      td_p <- tidy(fit, component = "persons")
      expect_identical(td_p$inference_status[1:4], rep("fixed_by_design", 4L))
      expect_true(all(is.na(td_p[1:4, c("std.error", "conf.low", "conf.high")])))
    }
  }

  # Scale-shift equivariance and WLE primary mode
  f0 <- fit_mfrm(d, "Essay", "Rater", "Score", model = "RSM", method = "MML",
                 anchors = anchors, control = list(quad_points = q_n, mml_integration = "fixed"))
  shift <- 1.75
  f1 <- fit_mfrm(d, "Essay", "Rater", "Score", model = "RSM", method = "MML",
                 anchors = transform(anchors, Anchor = Anchor + shift),
                 person_score = "WLE",
                 control = list(quad_points = q_n, mml_integration = "fixed"))
  expect_equal(as.numeric(logLik(f1)), as.numeric(logLik(f0)), tolerance = 1e-8)
  expect_equal(f1$facets$Estimate, f0$facets$Estimate + shift, tolerance = 1e-7)
  expect_equal(unname(f1$population$coefficients), unname(f0$population$coefficients) + shift, tolerance = 1e-7)
  expect_equal(f1$population$sigma, f0$population$sigma, tolerance = 1e-7)
  expect_equal(f1$steps$Estimate, f0$steps$Estimate, tolerance = 1e-7)
  expect_equal(f1$person$Estimate[1:4], anchors$Anchor + shift)
  expect_true(all(is.na(f1$person$ModelSE[1:4])))
  expect_identical(f1$person$ScoreMethod[1:4], rep("fixed_anchor", 4L))
  expect_identical(f1$person$ScoreMethod[5:nrow(scores)], rep("WLE", nrow(scores) - 4L))
})

test_that("MML all-persons-anchored mode is exact, skips quadrature, and guards population APIs", {
  d <- data.frame(
    Essay = rep(letters[1:6], each = 2),
    Rater = rep(c("A", "B"), 6),
    Score = c(0, 0, 0, 1, 1, 1, 1, 2, 2, 1, 2, 2),
    stringsAsFactors = FALSE
  )
  a <- data.frame(Facet = "Person", Level = letters[1:6], Anchor = c(-1.4, -0.6, -0.1, 0.4, 0.9, 1.5))

  # Must NOT emit fixed-population warning
  warns <- character()
  fit <- withCallingHandlers(
    fit_mfrm(d, "Essay", "Rater", "Score", model = "RSM", method = "MML", anchors = a),
    warning = function(w) { warns <<- c(warns, conditionMessage(w)); invokeRestart("muffleWarning") }
  )
  expect_false(any(grepl("Person population fixed", warns)))
  expect_true(fit$converged)
  expect_true(fit$readiness$ready)
  expect_identical(fit$encoding$pop_mode, 0L)
  expect_identical(fit$population$mode, "fixed_anchors")
  expect_true(is.na(fit$population$sigma))
  expect_identical(fit$quadrature_check$status, "exact_fixed_abilities")
  expect_true(isTRUE(fit$quadrature_check$stable))
  expect_true(all(is.finite(fit$person$PostInfitMnSq)))
  expect_equal(fit$person$PostInfitMnSq, fit$person$InfitMnSq, tolerance = 1e-10)
  expect_error(coef(fit, "population"), class = "mfrm_no_population")
  expect_error(confint(fit, component = "population"), class = "mfrm_no_population")
  expect_error(vcov(fit, component = "population"), class = "mfrm_no_population")
  expect_error(
    fit_mfrm(d, "Essay", "Rater", "Score", method = "MML", anchors = a, population_formula = ~ 1),
    "cannot be estimated without unanchored persons"
  )

  # Independent conditional likelihood & Hessian match
  nll <- function(par) {
    b <- par[1:2]
    st <- par[3]
    tot <- 0
    for (i in seq_len(nrow(d))) {
      th <- a$Anchor[match(d$Essay[i], a$Level)]
      eta <- th - b[match(d$Rater[i], c("A", "B"))]
      u <- c(0, eta - st, 2 * eta)
      m <- max(u)
      tot <- tot - (u[d$Score[i] + 1L] - (m + log(sum(exp(u - m)))))
    }
    tot
  }
  expect_equal(as.numeric(logLik(fit)), -nll(unname(fit$xi)), tolerance = 1e-9)
  xi_a <- unname(fit$xi)
  h_a <- 1e-4
  f0_a <- nll(xi_a)
  H_r <- matrix(0, 3L, 3L)
  for (j in 1:3) {
    ep <- em <- xi_a; ep[j] <- ep[j] + h_a; em[j] <- em[j] - h_a
    H_r[j, j] <- (nll(ep) - 2 * f0_a + nll(em)) / (h_a^2)
    if (j < 3L) for (k in (j + 1L):3L) {
      xpp <- xpm <- xmp <- xmm <- xi_a
      xpp[j] <- xpp[j] + h_a; xpp[k] <- xpp[k] + h_a
      xpm[j] <- xpm[j] + h_a; xpm[k] <- xpm[k] - h_a
      xmp[j] <- xmp[j] - h_a; xmp[k] <- xmp[k] + h_a
      xmm[j] <- xmm[j] - h_a; xmm[k] <- xmm[k] - h_a
      H_r[j, k] <- H_r[k, j] <- (nll(xpp) - nll(xpm) - nll(xmp) + nll(xmm)) / (4 * h_a^2)
    }
  }
  expect_equal(unname(vcov(fit, "design")), solve(H_r), tolerance = 1e-6)

  # Simulation: conditional works, population errors cleanly
  sim_c <- simulate(fit, nsim = 2, seed = 10, ability = "conditional")
  expect_equal(dim(sim_c), c(nrow(d), 2L))
  expect_error(simulate(fit, nsim = 2, seed = 10, ability = "population"), "No population distribution")

  # All-anchored anchor sensitivity releases one person under fixed N(0,1)
  sens <- mfrm_anchor_sensitivity(fit, list(B_minus_A = c(A = -1, B = 1)), facet = "Rater")
  expect_equal(nrow(sens), 7L)
  expect_true(all(grepl("fixed N\\(0, 1\\^2\\)", sens$Detail[-1L])))
  expect_equal(sens$Status[1L], "provided")
})

test_that("MML benchmarks link disjoint panels and support latent regression, sensitivity, and workflows", {
  # Disjoint panels both anchored vs one unanchored (3-category scores with real person spread)
  d <- data.frame(
    Essay = rep(sprintf("E%02d", 1:16), each = 2),
    Rater = c(rep(c("A1", "A2"), 8), rep(c("B1", "B2"), 8)),
    Score = c(
      0, 0,  2, 2,  0, 0,  0, 1,  1, 1,  1, 2,  2, 2,  2, 1,
      0, 0,  2, 2,  0, 1,  0, 0,  1, 1,  2, 1,  2, 2,  1, 2
    ),
    stringsAsFactors = FALSE
  )
  a_both <- data.frame(Facet = "Essay", Level = c("E01", "E02", "E09", "E10"), Anchor = c(-1.0, 1.0, -1.0, 1.0))
  f_both <- fit_mfrm(d, "Essay", "Rater", "Score", method = "MML", anchors = a_both,
                     warn_connectivity = FALSE, control = list(quad_points = 31L, mml_integration = "fixed"))
  expect_false(f_both$connectivity$connected)
  expect_true(f_both$readiness$ready)
  ct_both <- mfrm_contrasts(f_both, list(B1_A1 = c(A1 = -1, B1 = 1)), "Rater")$estimates
  expect_identical(ct_both$Status, "provided")
  expect_identical(ct_both$LinkBasis, "conditional on fixed abilities")

  a_one <- a_both[1:2, ]
  f_one <- fit_mfrm(d, "Essay", "Rater", "Score", method = "MML", anchors = a_one,
                    warn_connectivity = FALSE, control = list(quad_points = 31L, mml_integration = "fixed"))
  expect_false(f_one$readiness$ready)
  expect_true("disconnected_design" %in% f_one$readiness$reason_codes)
  expect_true("population_assumption_linked" %in% f_one$readiness$reason_codes)
  ct_one <- mfrm_contrasts(f_one, list(B1_A1 = c(A1 = -1, B1 = 1)), "Rater")$estimates
  expect_false(ct_one$WithinPersonSupport)
  expect_identical(ct_one$LinkBasis, "population model conditional on fixed abilities (without within-person support)")

  # Latent regression + person anchors on example_core
  core <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  pdata <- unique(core[c("Person", "Group")])
  a_core <- data.frame(Facet = "Person", Level = c("P001", "P002"), Anchor = c(-1, 1))
  f_reg <- fit_mfrm(core, "Person", facets, "Score", method = "MML",
                    anchors = a_core, population_formula = ~ Group, person_data = pdata,
                    control = list(quad_points = 15L, mml_integration = "fixed"))
  expect_true(f_reg$converged)
  expect_true(f_reg$readiness$ready)
  expect_equal(f_reg$person$Estimate[match(a_core$Level, f_reg$person$Person)], a_core$Anchor)

  # Group consisting solely of fixed persons is rank-deficient
  g_only <- pdata$Person[pdata$Group == pdata$Group[1L]]
  a_g <- data.frame(Facet = "Person", Level = g_only, Anchor = seq(-1, 1, length.out = length(g_only)))
  expect_error(
    fit_mfrm(core, "Person", facets, "Score", method = "MML",
             anchors = a_g, population_formula = ~ Group, person_data = pdata),
    "rank-deficient"
  )

  # Negative guards: penalized MML rejects person anchors
  expect_error(
    fit_mfrm(core, "Person", facets, "Score", method = "MML", anchors = a_core,
             control = list(facet_shrinkage = "laplace", facet_prior_sd = 2)),
    "ordinary RSM/PCM JML or MML"
  )
  expect_error(
    fit_mfrm(core, "Person", facets, "Score", method = "MML", anchors = a_core,
             facet_interactions = list(c("Rater", "Criterion")),
             spec = list(interaction_policy = "regularized")),
    "ordinary RSM/PCM JML or MML"
  )

  # mfrm_anchor_sensitivity() on MML (multi-anchor and single-anchor release)
  w <- list(B_A = c(R01 = -1, R02 = 1))
  f_multi <- fit_mfrm(core, "Person", facets, "Score", method = "MML", anchors = a_core,
                      control = list(quad_points = 15L, mml_integration = "fixed"))
  sens_m <- mfrm_anchor_sensitivity(f_multi, w, "Rater")
  expect_equal(nrow(sens_m), 3L)
  expect_true(all(sens_m$Status == "provided"))
  ref1 <- mfrm_contrasts(
    fit_mfrm(core, "Person", facets, "Score", method = "MML", anchors = a_core[-1L, ],
             control = list(quad_points = 15L, mml_integration = "fixed")),
    w, "Rater"
  )$estimates
  expect_equal(sens_m$Estimate[2L], ref1$Estimate, tolerance = 1e-7)
  expect_equal(sens_m$SE[2L], ref1$SE, tolerance = 1e-7)

  f_one_anc <- fit_mfrm(core, "Person", facets, "Score", method = "MML", anchors = a_core[1L, ],
                        control = list(quad_points = 15L, mml_integration = "fixed"))
  sens_1 <- mfrm_anchor_sensitivity(f_one_anc, w, "Rater")
  f_unanc <- fit_mfrm(core, "Person", facets, "Score", method = "MML",
                      control = list(quad_points = 15L, mml_integration = "fixed"))
  ref0 <- mfrm_contrasts(f_unanc, w, "Rater")$estimates
  expect_identical(sens_1$Status[2L], "provided")
  expect_equal(sens_1$Estimate[2L], ref0$Estimate, tolerance = 1e-7)
  expect_equal(sens_1$SE[2L], ref0$SE, tolerance = 1e-7)

  # AIC() rejects mixed anchored vs unanchored MML, accepts RSM vs PCM with same anchors
  expect_error(AIC(f_multi, f_unanc))
  f_pcm <- fit_mfrm(core, "Person", facets, "Score", model = "PCM", step_facet = "Criterion",
                    method = "MML", anchors = a_core,
                    control = list(quad_points = 15L, mml_integration = "fixed"))
  expect_equal(nrow(AIC(f_multi, f_pcm)), 2L)

  # anchor_to_baseline(include_person = TRUE, method = "MML") + drift_reference
  base_mml <- fit_mfrm(core, "Person", facets, "Score", method = "MML",
                       control = list(quad_points = 15L, mml_integration = "fixed"))
  expect_warning(linked_mml <- anchor_to_baseline(core, base_mml, "Person", facets, "Score",
                                   method = "MML", anchor_facets = character(),
                                   include_person = TRUE,
                                   control = list(quad_points = 15L, mml_integration = "fixed")),
                 "unverified quadrature")
  expect_identical(linked_mml$fit$population$mode, "fixed_anchors")
  expect_equal(linked_mml$fit$person$Estimate, base_mml$person$Estimate)
  # Plugging in shrunk EAPs as fixed known abilities approximates (does not equal) the marginal MLE
  expect_lt(max(abs(linked_mml$fit$facets$Estimate - base_mml$facets$Estimate)), 0.02)
  expect_gt(stats::cor(linked_mml$fit$facets$Estimate, base_mml$facets$Estimate), 0.999)

  expect_warning(linked_ref <- anchor_to_baseline(core, base_mml, "Person", facets, "Score",
                                   method = "MML", anchor_facets = "Criterion",
                                   include_person = TRUE,
                                   drift_reference = data.frame(Facet = "Criterion", Level = "Accuracy"),
                                   control = list(quad_points = 15L, mml_integration = "fixed")),
                 "unverified quadrature")
  expect_true(any(linked_ref$drift$Status == "reference_anchor"))

  # Workflow, diagnostics, simulate(ability = "population"), update, saveRDS round-trip
  wf <- mfrm_analysis(core, "Person", facets, "Score", method = "MML",
                      anchors = a_core, cut_scores = 2.5,
                      control = list(quad_points = 15L, mml_integration = "fixed"))
  expect_true(wf$fit$readiness$ready)
  expect_s3_class(glance(wf), "tbl_df")
  expect_s3_class(augment(wf), "tbl_df")
  expect_true(is.numeric(predict(wf$fit, type = "fair")))
  expect_equal(nrow(simulate(wf$fit, nsim = 2, seed = 7, ability = "population")), nrow(core))
  upd <- update(wf$fit, control = list(quad_points = 21L))
  expect_equal(upd$person$Estimate[1:2], a_core$Anchor)
  tmp <- tempfile(fileext = ".rds")
  saveRDS(wf$fit, tmp)
  restored <- readRDS(tmp)
  expect_identical(restored$person$ScoreMethod[1:2], rep("fixed_anchor", 2L))
  expect_equal(mfrm_contrasts(restored, w, "Rater")$estimates,
               mfrm_contrasts(wf$fit, w, "Rater")$estimates)
})
