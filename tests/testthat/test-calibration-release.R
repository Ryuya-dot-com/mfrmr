# Connected incomplete panel, generated independently of the calibration engine.
release_panel <- function() {
  set.seed(417)
  d <- expand.grid(Person = seq_len(96), Rater = sprintf("R%02d", 1:6),
                   Criterion = paste0("C", 1:3), stringsAsFactors = FALSE)
  rater <- match(d$Rater, unique(d$Rater))
  criterion <- match(d$Criterion, unique(d$Criterion))
  keep <- (d$Person + rater) %% 3L != 0L
  d <- d[keep, ]
  theta <- rnorm(96, .4, 1.35)
  eta <- theta[d$Person] - seq(-.6, .6, length.out = 6)[rater[keep]] -
    c(-.2, 0, .2)[criterion[keep]]
  mass <- cbind(1, exp(eta + .6), exp(2 * eta))
  p <- mass / rowSums(mass)
  u <- runif(nrow(d))
  d$Score <- (u > p[, 1]) + (u > rowSums(p[, 1:2]))
  d
}

test_that("element and group anchors preserve the Rasch origin shift on an incomplete panel", {
  skip_on_cran()
  d <- release_panel()
  for (model in c("RSM", "PCM")) {
    fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
        model = model, step_facet = if (model == "PCM") "Criterion",
        quad_points = 63L, mml_integration = "fixed", ...)
    base <- fit()
    r <- subset(base$facets, Facet == "Rater")
    plan <- transform(d[1:18, ], theta = 0)
    for (n in c(1L, 3L, 6L, 0L)) {
      members <- seq_len(if (n) n else 3L)
      a <- data.frame(Facet = "Rater", Level = r$Level[members], Anchor = r$Estimate[members] + .5)
      anchored <- if (n) fit(anchors = a) else fit(population_formula = ~1,
        group_anchors = transform(a, Group = "linked", GroupValue = mean(Anchor)))
      expect_lt(abs(anchored$loglik - base$loglik), 1e-6)
      expect_equal(subset(anchored$facets, Facet == "Rater")$Estimate, r$Estimate + .5, tolerance = 1e-5)
      expect_equal(anchored$population$coefficients, base$population$coefficients + .5, tolerance = 1e-5)
      expect_equal(anchored$population$sigma, base$population$sigma, tolerance = 1e-5)
      expect_equal(anchored$person$Estimate, base$person$Estimate + .5, tolerance = 1e-5)
      expect_equal(predict(anchored, transform(plan, theta = .5), type = "probs"),
                   predict(base, plan, type = "probs"), tolerance = 1e-5)
    }
    members <- seq_len(3L)
    group <- data.frame(Facet = "Rater", Level = r$Level[members], Group = "G",
                        GroupValue = mean(r$Estimate[members]) + .5)
    linked <- fit(group_anchors = group, noncenter_facet = "Rater")
    expect_equal(linked$population$coefficients, base$population$coefficients + .5, tolerance = 1e-5)
    expect_equal(linked$loglik, base$loglik, tolerance = 1e-7)
    free_origin <- fit(noncenter_facet = "Rater")
    expect_length(free_origin$population$coefficients, 0L)
    # Incompatible relative anchors impose a substantive restriction.
    a <- data.frame(Facet = "Rater", Level = r$Level[1:2], Anchor = r$Estimate[1:2] + c(.5, -.5))
    expect_lt(fit(anchors = a)$loglik, base$loglik - .01)
  }
})

test_that("fixed, mean-only and free normal populations compare on their marginal likelihood", {
  skip_on_cran()
  d <- release_panel()
  fit <- function(...) suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", ...))
  fixed <- fit(population_sd = 1)
  mean_only <- fit(population_formula = ~1, population_sd = 1)
  free <- fit()
  cmp <- compare_mfrm(fixed, mean_only, free, nested = TRUE)
  expect_true(cmp$comparison_basis$ic_comparable)
  expect_equal(cmp$lrt$df, c(1L, 1L))
  expect_equal(cmp$lrt$ChiSq, 2 * diff(c(fixed$loglik, mean_only$loglik, free$loglik)))
  expect_true(all(is.finite(cmp$table$DeltaAIC)))
  direct <- anova(fixed, free)
  expect_equal(direct$lrt$df, 2L)
  expect_equal(direct$lrt$ChiSq, 2 * (free$loglik - fixed$loglik))
  people <- data.frame(Person = 1:96, X = (1:96) %% 2L, Y = (1:96) %% 5L)
  by_group <- fit(population_formula = ~X, person_data = people)
  expect_equal(compare_mfrm(free, by_group, nested = TRUE)$lrt$df, 1L)
  other <- fit(population_formula = ~Y, person_data = people)
  cmp <- compare_mfrm(by_group, other, nested = TRUE, warn_constraints = FALSE)
  expect_true(cmp$comparison_basis$ic_comparable)
  expect_null(cmp$lrt)
  expect_identical(cmp$comparison_basis$lrt_status, "ineligible")
})

test_that("estimated mean with supplied SD reproduces independent normal integration", {
  # Two anchored binary items. The three counts summarize observed ordered patterns.
  k <- rep(0:2, times = c(10, 24, 26))
  d <- expand.grid(Person = seq_along(k), Item = c("A", "B"), stringsAsFactors = FALSE)
  first <- k == 2 | (k == 1 & seq_along(k) %% 2 == 0)
  d$Score <- as.integer(c(first, k - first))
  a <- data.frame(Facet = "Item", Level = c("A", "B"), Anchor = 0)
  ll <- function(mu) sum(c(10, 24, 26) * log(vapply(0:2, function(s) {
    integrate(function(z) dnorm(z) * plogis(mu + .5 * z)^s *
                plogis(-mu - .5 * z)^(2 - s), -Inf, Inf, rel.tol = 1e-12)$value
  }, numeric(1))))
  ref <- optimize(ll, c(-4, 4), maximum = TRUE, tol = 1e-10)
  h <- 1e-3
  ref_se <- h / sqrt(2 * ref$objective - ll(ref$maximum + h) - ll(ref$maximum - h))
  for (integration in c("fixed", "adaptive")) {
    expect_warning(f <- fit_mfrm(d, "Person", "Item", "Score", anchors = a,
      population_formula = ~1, person_data = data.frame(Person = seq_along(k)),
      spec = list(population_sd = .5), mml_integration = integration, quad_points = 41L),
      class = "mfrm_fixed_population_warning")
    expect_identical(f$population$sigma, .5)
    expect_equal(unname(f$population$coefficients), ref$maximum, tolerance = 1e-5)
    expect_equal(f$loglik, ref$objective, tolerance = 1e-8)
    expect_equal(f$population$table$ModelSE[1], ref_se, tolerance = 1e-4)
    expect_false("Pop:log_sd" %in% names(f$xi))
    ci <- confint(f, component = "population")
    expect_true(all(is.finite(ci["Pop:(Intercept)", ])))
    expect_true(all(is.na(ci["Pop:SD", ])))
    expect_equal(unname(attr(ci, "reason_code")), "population_variance_fixed")
  }
  expect_warning(batch <- mfrm_batch_fit(d, "Person", "Item", "Score", anchors = a,
      score_matrix = matrix(d$Score, ncol = 1L), population_formula = ~1,
      population_sd = .5, mml_integration = "fixed", quad_points = 41L),
      class = "mfrm_fixed_population_warning")
  expect_equal(batch[[1]]$population$sigma, .5)
  expect_equal(batch[[1]]$loglik, ref$objective, tolerance = 1e-8)
})

test_that("linking retains a fixed SD and mixed-estimator displays identify their scope", {
  skip_on_cran()
  d <- release_panel()
  facets <- c("Rater", "Criterion")
  f <- suppressWarnings(fit_mfrm(d, "Person", facets, "Score", population_formula = ~1,
    population_sd = .5, mml_integration = "fixed"))
  linked <- suppressWarnings(anchor_to_baseline(d, f, "Person", facets, "Score", anchor_facets = "Rater",
    mml_integration = "fixed")$fit)
  expect_identical(linked$population$mode, "fixed_sd")
  expect_equal(linked$population$sigma, .5)
  expect_equal(linked$loglik, f$loglik, tolerance = 1e-7)
  expect_output(print(summary(f)), "conditionally independent")
  joint <- fit_mfrm(d, "Person", facets, "Score", method = "JML")
  expect_output(print(joint), "Finite person measures")
  cmp <- compare_mfrm(f, joint, warn_constraints = FALSE)
  expect_equal(cmp$table$BIC_N, c(f$n_person, joint$n_obs))
  expect_equal(cmp$table$BICUnit, c("persons", "ratings"))
  expect_true(all(is.finite(cmp$table$AIC)))
  expect_false("AIC" %in% names(summary(cmp)$table))
  expect_match(summary(cmp)$comparison_note, "different likelihoods")
})

test_that("turnover linking preserves both facet origins and fixed transitions", {
  skip_on_cran()
  d <- release_panel()
  base <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  av <- subset(base$facets, Level %in% c("R01", "C1"))
  av$Anchor <- av$Estimate + ifelse(av$Facet == "Rater", .5, .2)
  ref <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", anchors = av)
  new <- d
  new$Rater <- chartr("456", "789", d$Rater)
  new$Criterion[new$Criterion == "C3"] <- "new task"
  steps <- transform(ref$steps, Level = ScaleLevel, From = FromCategory, To = ToCategory, Value = Estimate)
  link <- suppressWarnings(anchor_to_baseline(new, ref, "Person", c("Rater", "Criterion"), "Score",
    step_constraints = steps[c("Level", "From", "To", "Value")], anchor_policy = "silent"))
  expect_equal(link$fit$population$coefficients, base$population$coefficients + .7, tolerance = 2e-5)
  expect_equal(link$fit$loglik, base$loglik, tolerance = 1e-7)
  expected <- ref$facets
  expected$Level[expected$Facet == "Rater"] <- chartr("456", "789", expected$Level[expected$Facet == "Rater"])
  expected$Level[expected$Level == "C3"] <- "new task"
  expect_equal(link$fit$facets$Estimate, expected$Estimate[match(link$fit$facets$Level, expected$Level)], tolerance = 2e-5)
  expect_equal(link$fit$steps$Estimate, ref$steps$Estimate, tolerance = 1e-8)
  expect_output(print(summary(link)), "Anchored calibration")
  expect_output(print(compare_mfrm(base, ref)), "Model comparison")
  for (method in c("CML", "JML")) {
    f <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score", method = method)
    anc <- make_anchor_table(f, readiness_policy = "review")
    anc$Anchor <- anc$Anchor + ifelse(anc$Facet == "Rater", .5, .2)
    fixed <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score", method = method, anchors = anc)
    expect_equal(fixed$loglik, f$loglik, tolerance = 1e-6)
    expect_equal(fixed$facets$Estimate, anc$Anchor, tolerance = 1e-8)
    expect_equal(fixed$encoding$pop_mode, 0L)
    ok <- is.finite(fixed$person$Estimate) & is.finite(f$person$Estimate)
    expect_equal(fixed$person$Estimate[ok], f$person$Estimate[ok] + .7, tolerance = 2e-4)
  }
})

test_that("common-rater alignment removes origin shifts and propagates covariance", {
  d <- release_panel()
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  w <- f
  hit <- w$facets$Facet == "Rater"
  w$facets$Estimate[hit] <- w$facets$Estimate[hit] + 1
  w$facets$Level[which(hit)[4:6]] <- c("R07","R08","R09")
  w$encoding$facet_levels$Rater[4:6] <- c("R07","R08","R09")
  waves <- list(baseline = f, nextwave = w)
  screen <- function(...) detect_anchor_drift(waves, facets = "Rater", independent_waves = TRUE, ...)$table
  a <- screen()
  P <- diag(3) - matrix(1/3, 3, 3)
  V <- 2 * vcov(f, facet = "Rater")[1:3,1:3]
  expect_equal(a$SE, unname(sqrt(diag(P %*% V %*% P))), tolerance = 1e-10)
  expect_equal(a$Drift, rep(0, 3), tolerance = 1e-10)
  expect_output(print(detect_anchor_drift(waves, "Rater")), "Anchor drift")
  expect_false(any(a$Flagged))
  expect_true(all(is.na(detect_anchor_drift(waves, "Rater")$table$Flagged)))
  waves$nextwave$facets$Estimate[which(hit)[1]] <- waves$nextwave$facets$Estimate[which(hit)[1]] + 2
  set.seed(31)
  before <- .Random.seed
  med <- screen(alignment = "median")
  expect_identical(.Random.seed, before)
  expect_equal(med$Drift, c(2, 0, 0), tolerance = 1e-10)
  expect_equal(med$Flagged, c(TRUE, FALSE, FALSE))
  waves$nextwave$facets$Level[which(hit)[2:3]] <- c("new1","new2")
  expect_identical(screen()$Status, "insufficient_common_elements")
})

test_that("input integrity and EB calibration propagate to public results", {
  d <- release_panel()
  # Keep every rater, criterion and assignment pattern for the parsing checks.
  if (!mfrmr_full_regression()) d <- d[d$Person <= 24L, ]
  facets <- c("Rater", "Criterion")
  fit <- function(x, ...) fit_mfrm(x, "Person", facets, "Score", ...)
  altered <- d
  altered$Rater[1] <- paste0(altered$Rater[1], " ")
  expect_warning(f <- fit(altered), "Trimmed")
  desc <- describe_mfrm_data(altered, "Person", facets, "Score")
  expect_equal(desc$overview$Observations, f$encoding$n_obs)
  expect_equal(length(f$encoding$facet_levels$Rater), 6L)
  expect_equal(f$encoding$facet_levels$Rater, sort(unique(trimws(altered$Rater))))
  expect_equal(as.numeric(predict(f, altered)), as.numeric(fitted(f)))
  expect_s3_class(mfrm_workflow(altered, "Person", facets, "Score", fit = f), "tidymfrm")
  gapped <- transform(d, Score = ifelse(Score == 2, 4, Score))
  expect_warning(gdesc <- describe_mfrm_data(gapped, "Person", facets, "Score"), "Missing intermediate")
  gf <- suppressWarnings(fit(gapped))
  expect_identical(gdesc$score_support$unused_score_categories, 2:3)
  expect_equal(gdesc$overview$Categories, gf$encoding$n_cat)
  expect_equal(gf$encoding$score0 + gf$rating_min, gapped$Score)
  collapsed <- suppressWarnings(describe_mfrm_data(gapped, "Person", facets, "Score", category_policy = "collapse"))
  expect_true(collapsed$overview$ScoreRecoded)
  blanks <- d
  blanks$Rater[1] <- " "
  expect_error(fit(blanks), "Blank.*Rater.*row 1")
  mixed <- transform(d, Score = as.character(Score))
  mixed$Score[2] <- "oops"
  expect_error(fit(mixed), "row 2.*oops")
  expect_error(describe_mfrm_data(mixed, "Person", facets, "Score"), "row 2.*oops")
  expect_error(fit(transform(d, Weight = -1), weight = "Weight"), "weight at row")
  expect_warning(dup <- fit(rbind(d,d)), "Repeated person-facet.*InputRow.*mfrmr_messages")
  expect_output(print(dup), "duplicate imports")
  expect_true("repeated_rating_cells_require_review" %in% dup$readiness$reason_codes)
  weights <- fit(transform(d, Weight = 2), weight = "Weight")
  expect_equal(dup$loglik, weights$loglik, tolerance = 1e-7)
  expect_identical(dup$readiness$status, weights$readiness$status)
  anc <- data.frame(Facet = "Rater", Level = "R1", Anchor = 0)
  expect_error(fit(d, anchors = anc), "R1.*R01")
  expect_warning(unmatched <- fit(d, anchors = anc, on_unmatched_anchor = "warn"), "R01")
  expect_true("unmatched_anchor" %in% unmatched$readiness$reason_codes)
  expect_error(predict(f, newdata = head(d), type = "fair"), "Fair scores")
  expect_equal(compute_information(f), compute_information(f, exposure_basis = "unique_contexts"))
})

test_that("new cohorts recover severity and population location on the baseline scale", {
  skip_on_cran()
  set.seed(78463)
  set.seed(271828)
  severity <- c(R01=-.6,R02=-.4,R03=-.2,R04=.2,R05=.4,R06=.6,R07=1,R08=1.2,R09=.8)
  wave <- function(ids, mu, prefix) {
   n <- 800L
   theta <- rnorm(n,mu,1)
   r <- as.vector(replicate(n, sample(ids,2)))
   d <- data.frame(Person=paste0(prefix,rep(seq_len(n),each=6)), Rater=rep(r,each=3),
                   Task=rep(c("T1","T2","T3"),2*n))
   eta <- rep(theta,each=6)-severity[d$Rater]-rep(c(-.4,0,.4),2*n)
   cutoff <- cbind(1,exp(eta+.5),exp(2*eta))
   p <- cutoff / rowSums(cutoff)
   u <- runif(nrow(d))
   d$Score <- (u>p[,1])+(u>p[,1]+p[,2])
   d
  }
  a <- wave(names(severity)[1:6],0,"A")
  b <- wave(names(severity)[c(1:3,7:9)],.5,"B")
  f <- fit_mfrm(a,"Person",c("Rater","Task"),"Score")
  g <- fit_mfrm(b,"Person",c("Rater","Task"),"Score")
  h <- anchor_to_baseline(b,f,"Person",c("Rater","Task"),"Score",anchor_policy="silent")$fit
  new_raters <- subset(h$facets, Level %in% names(severity)[7:9])
  expect_lt(max(abs(new_raters$Estimate - severity[new_raters$Level])), .30)
  expect_equal(unname(h$population$coefficients), .5, tolerance = .15)
  drift <- detect_anchor_drift(list(f,g), "Rater")$table
  expect_equal(drift$CommonN, rep(3L,3L))
  expect_false(any(drift$Flagged))
})

test_that("free discrimination rejects active JML adjustments and preserves interior scores", {
  set.seed(4093)
  d <- expand.grid(Person = 1:120, Rater = LETTERS[1:3], Task = letters[1:3])
  d$Score <- rbinom(nrow(d), 1, plogis(rnorm(120)[d$Person] + .6 * (d$Rater == "A")))
  d <- d[!(d$Person < 20 & d$Rater == "A"), ]
  d$Score[d$Person < 20] <- 0
  for (type in c("full_predictor", "ability_only")) {
    run <- function(x) fit_mfrm(d, "Person", c("Rater","Task"), "Score", model = "GPCM", method = "JML",
      slope_facet = "Rater", step_facet = "Common", xtreme = x, slope_prior_sd = .22, slope_type = type)
    expect_error(run(.3), "scale origin.*xtreme = 0")
    f <- run(0)
    expect_true(f$converged)
    residual <- as.numeric(fitted(f)) - d$Score
    a <- f$alpha_obs
    offset_scale <- if (type == "full_predictor") a else 1
    p <- match(d$Person, f$person$Person)
    theta <- f$person$Estimate[p]
    predictor <- if (type == "full_predictor") qlogis(as.numeric(fitted(f))) else a * theta
    active <- f$person$ExtremeFlag[p] == 0L
    location_score <- tapply((offset_scale * residual)[active], d$Rater[active], sum)
    expect_lt(diff(range(location_score)), 1e-4)
    slope_score <- tapply((predictor * residual)[active], d$Rater[active], sum) +
      f$slopes$LogEstimate / .22^2
    expect_lt(diff(range(slope_score)), 1e-4)
  }
})

test_that("GMFRM partial anchors preserve the calibrated full-predictor scale", {
  d <- load_mfrmr_data("example_operational")
  fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    model = "GPCM", slope_facet = "Criterion", quad_points = 63L, mml_integration = "fixed", ...)
  base <- fit()
  r <- subset(base$facets, Facet == "Rater")
  a <- data.frame(Facet = "Rater", Level = r$Level[1:3], Anchor = r$Estimate[1:3] + .5)
  g <- transform(a, Group = "link", GroupValue = mean(Anchor))
  for (linked in list(fit(anchors = a), fit(group_anchors = g, noncenter_facet = "Rater"))) {
    expect_lt(abs(linked$loglik - base$loglik), 1e-6)
    expect_equal(subset(linked$facets, Facet == "Rater")$Estimate, r$Estimate + .5, tolerance = 1e-5)
    expect_equal(linked$population$coefficients, base$population$coefficients + .5, tolerance = 1e-5)
    expect_equal(linked$slopes$Estimate, base$slopes$Estimate, tolerance = 1e-5)
    expect_equal(fitted(linked), fitted(base), tolerance = 1e-5)
  }
  legacy <- fit(anchors = a, centering_scope = "remainder")
  expect_lt(abs(sum(subset(legacy$facets, Facet == "Rater")$Estimate[4:6])), 1e-10)
  expect_warning(fixed_mean <- fit(anchors = a, population_formula = ~0), "restricts the cohort location")
  expect_identical(fixed_mean$population$fixed_assumption$reason_code, "anchored_population_location_restricted")
  expect_length(fit(anchors = a, noncenter_facet = "Criterion")$population$coefficients, 0L)
})

test_that("anchor restrictions follow the mean design and retained levels in a batch", {
  d <- load_mfrmr_data("example_operational")
  a <- data.frame(Facet = "Rater", Level = c("R01", "R02"), Anchor = c(-.3, .2))
  people <- data.frame(Person = unique(d$Person))
  people$Group <- factor(seq_len(nrow(people)) %% 2L)
  # The two group indicators together span a freely estimable constant.
  by_group <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", anchors = a,
    population_formula = ~0 + Group, person_data = people)
  expect_null(by_group$population$fixed_assumption)
  two <- subset(d, Rater %in% a$Level)
  expect_warning(batch <- mfrm_batch_fit(list(two, d), "Person", c("Rater", "Criterion"), "Score",
    anchors = a, population_formula = ~0, return_fits = FALSE), "restricts the cohort location")
  notes <- attr(batch, "population_assumptions_by_replicate")
  expect_length(notes, 2L)
  expect_null(notes[[1]])
  expect_identical(notes[[2]]$reason_code, "anchored_population_location_restricted")
})

test_that("generalized JML estimates the person mean on the calibrated scale", {
  d <- load_mfrmr_data("example_operational")
  fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML", ...)
  base <- fit()
  lap <- fit(facet_shrinkage = "laplace", facet_prior_sd = 1e3)
  expect_lt(abs(lap$loglik - base$loglik), 1e-5)
  expect_equal(lap$steps$Estimate, base$steps$Estimate, tolerance = 1e-4)
  gm <- function(...) fit(model = "GPCM", slope_facet = "Rater", step_facet = "Common", ...)
  free <- gm()
  centered <- gm(noncenter_facet = "Criterion")
  expect_lt(abs(free$loglik - centered$loglik), 1e-6)
  expect_equal(as.numeric(fitted(free)), as.numeric(fitted(centered)), tolerance = 1e-5)
  theta <- centered$person$Estimate
  expect_lt(abs(mean(theta[is.finite(theta)])), 1e-8)
  expect_equal(attr(logLik(free), "df"), attr(logLik(centered), "df"))
})

test_that("person-centered joint information uses the active-person contrast space", {
  d <- expand.grid(Person = 1:12, Rater = 1:4)
  d$Score <- as.integer((d$Person + 2L * d$Rater) %% 7L < 2L + d$Person %% 4L)
  fit <- fit_mfrm(d, "Person", "Rater", "Score", method = "JML",
    noncenter_facet = "Rater", facet_shrinkage = "laplace", facet_prior_sd = 2)
  active <- which(is.finite(fit$person$Estimate))
  rows <- which(d$Person %in% active)
  contrast <- contr.sum(length(active))
  X <- cbind(contrast[match(d$Person[rows], active), , drop = FALSE],
             -diag(4)[d$Rater[rows], , drop = FALSE])
  prob <- fitted(fit)[rows]
  H <- crossprod(X * sqrt(prob * (1 - prob)))
  raters <- ncol(H) - 3:0
  diag(H)[raters] <- diag(H)[raters] + .25
  expect_equal(unname(fit$covariance_sandwich$Rater), unname(solve(H)[raters, raters]), tolerance = 1e-5)
  persons <- seq_len(ncol(contrast))
  V <- contrast %*% solve(H[persons, persons]) %*% t(contrast)
  expect_equal(fit$person$ConditionalSE[active]^2, unname(diag(V)), tolerance = 1e-5)
})

test_that("likelihood criteria agree on the sample unit and comparison eligibility", {
  skip_on_cran()
  d <- readRDS(test_path("fixtures", "tam-population-RSM.rds"))$ratings
  fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", ...)
  m <- fit()
  expect_warning(fixed <- fit(population_sd = 1), class = "mfrm_fixed_population_warning")
  j <- fit(method = "JML")
  expect_equal(nobs(m), 1440L)
  expect_equal(attr(logLik(m), "nobs"), 240L)
  expect_equal(attr(logLik(j), "nobs"), nobs(j))
  expect_equal(BIC(m), BIC(logLik(m)))
  expect_equal(BIC(m), m$bic)
  cmp <- compare_mfrm(m, fixed)
  expect_true(cmp$comparison_basis$ic_comparable)
  expect_equal(BIC(m, fixed)$BIC, cmp$table$BIC)
  expect_equal(rownames(BIC(m, fixed)), c("m", "fixed"))
  expect_equal(AIC(fixed, m, k = 4)$AIC, c(AIC(fixed, k = 4), AIC(m, k = 4)))
  expect_equal(BIC(fixed, m)$BIC, rev(cmp$table$BIC))
  for (ic in list(AIC, BIC)) {
    expect_error(ic(m, j), "different likelihoods")
    expect_error(ic(j, m), "different likelihoods")
    unready <- m
    unready$converged <- FALSE
    expect_error(ic(m, unready), "optimizer_not_converged")
    expect_error(ic(m, lm(Score ~ 1, data = d)), "calibration")
  }
  expect_error(AIC(m, k = NA_real_), "finite")
})

test_that("facet intervals survive extraction, rereading, workflow tables and reports", {
  skip_on_cran()
  d <- readRDS(test_path("fixtures", "tam-population-RSM.rds"))$ratings
  m <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  wf <- step_mfrm_diagnose(mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = m))
  wf <- unserialize(serialize(wf, NULL))
  for (basis in c("model", "real", "sandwich")) {
    ci <- confint(m, component = "facets", se_type = basis, level = .9)
    tb <- tidy(m, "facets", se_type = basis, conf.level = .9)
    expect_equal(unname(as.matrix(tb[c("conf.low", "conf.high")])), unname(ci))
    expect_equal(tb$std.error, (ci[, 2] - ci[, 1]) / (2 * qnorm(.95)), ignore_attr = TRUE)
    expect_identical(unique(tb$interval_basis), basis)
    expect_equal(tidy(wf, "facets", se_type = basis, conf.level = .9), tb)
    rt <- tidy(wf, "raters", se_type = basis, conf.level = .9)
    r <- which(tb$facet == "Rater")
    expect_equal(rt$conf.low, tb$conf.low[r][match(rt$term, tb$term[r])], ignore_attr = TRUE)
  }
  ci <- confint(m, component = "facets", se_type = "sandwich", level = .9)
  first <- as.character(d$Rater[1L])
  expected <- sprintf("%.7f", ci[paste0("Rater:", first), 1L])
  for (txt in list(format_mfrm_table(wf, "raters", se_type = "sandwich", level = .9, digits = 7),
                   render_mfrm_report(wf, se_type = "sandwich", level = .9, digits = 7),
                   render_mfrm_report(wf, rater = first, se_type = "sandwich", level = .9, digits = 7),
                   render_mfrm_report(wf, format = "html", rater = first, se_type = "sandwich", level = .9, digits = 7))) {
    expect_match(txt, expected, fixed = TRUE)
    expect_match(txt, "sandwich", ignore.case = TRUE)
  }
  steps <- tidy(m, "steps", se_type = "sandwich")
  expect_equal(unname(steps$conf.high), unname(confint(m, "steps", se_type = "sandwich")[, 2L]))
  pending <- m
  pending$converged <- FALSE
  held <- tidy(pending, se_type = "sandwich")
  expect_true(all(is.na(held$conf.low) & held$inference_status == "review_required"))
  expect_true(all(grepl("optimizer_not_converged", held$inference_reason)))
  td_default <- tidy(m)
  expect_identical(unique(td_default$interval_basis), "model")
  expect_equal(td_default$conf.low, confint(m, "facets", se_type = "model")[, 1], ignore_attr = TRUE)
  expect_equal(td_default$conf.high, confint(m, "facets", se_type = "model")[, 2], ignore_attr = TRUE)
  expect_equal(td_default$std.error, td_default$interval.se)
  expect_identical(td_default, tidy(m, se_type = "model"))
  td_real <- tidy(m, use_real_se = TRUE)
  expect_identical(unique(td_real$interval_basis), "real")
  expect_equal(td_real$conf.low, confint(m, "facets", se_type = "real")[, 1], ignore_attr = TRUE)
  expect_equal(td_real$std.error, td_real$real.se)
  expect_equal(td_real$std.error, td_real$interval.se)
  expect_identical(td_real, tidy(m, se_type = "real"))
  expect_identical(tidy(pending), tidy(pending, se_type = "model"))
  expect_identical(tidy(pending, use_real_se = TRUE), tidy(pending, se_type = "real"))
  for (bad in list(NA, "yes", 1, c(TRUE, FALSE))) {
    expect_error(tidy(m, use_real_se = bad), "use_real_se")
    expect_error(tidy(wf, use_real_se = bad), "use_real_se")
  }
  expect_error(tidy(m, "persons", se_type = "sandwich"), "Sandwich SE")
  expect_error(tidy(wf, "dff", se_type = "sandwich"), "calibration intervals")
  expect_error(confint(m, "steps", se_type = "real"), "Real SE")
  j <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML")
  expect_error(tidy(j, se_type = "sandwich"), "Sandwich SE")
  pt <- tidy(j, "persons")
  extreme <- !is.finite(pt$estimate)
  expect_equal(sum(extreme), 22L)
  expect_true(all(pt$inference_status[extreme] == "unavailable"))
  expect_true(all(pt$inference_reason[extreme] == "extreme_person_score"))
  expect_true(all(is.na(pt$conf.low[extreme]) & is.na(pt$conf.high[extreme])))
  expect_true(all(pt$calibration_status == "ready"))
  expect_true(all(pt$inference_status[!extreme] == "review_required" &
                  pt$person_interval_status[!extreme] == "review"))
  withheld <- attr(confint(j, "person"), "reason_code")
  expect_equal(names(withheld), paste0("Person:", pt$term[extreme]))
  expect_match(format_mfrm_table(j, "persons"), "extreme_person_score")
})

test_that("JML entry points agree on extreme totals and decision denominators", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  d$Score[d$Person == "P001"] <- 1
  d$Score[d$Person == "P002"] <- 4
  f <- fit_mfrm(d, "Person", fs, "Score", method = "JML")
  wf <- mfrm_workflow(d, "Person", fs, "Score")
  w <- mfrm_analysis(d, "Person", fs, "Score", method = "JML", cut_scores = 2.5)
  b <- mfrm_batch_fit(d, "Person", fs, "Score", score_matrix = cbind(one = d$Score), method = "JML")
  for (other in list(w$fit, b[[1L]], step_mfrm_measure(wf, method = "JMLE")$fit)) {
    expect_equal(other$control$xtreme, 0)
    expect_equal(other$person, f$person)
  }
  dec <- w$diagnostics$decisions
  expect_equal(c(dec$PassCount, dec$DecisionEligible, dec$PassAvailable, dec$FiniteMeasureCount,
                 dec$ExtremeResolved, dec$ExtremeExcluded, dec$Available_ModelSE),
               c(25, 48, 48, 46, 2, 0, 48))
  expect_identical(dec$ProbabilityBasis, "profile_likelihood_ratio")
  expect_match(dec$InferenceReason, "extreme_person_score")
  expect_match(capture.output(print(w)) |> paste(collapse = " "), "Cutoff decisions require review")
  expect_equal(summary(w)$metadata$calibration$Xtreme, 0)
  md <- render_mfrm_report(w)
  expect_true(grepl("xtreme = 0", md, fixed = TRUE))
  expect_match(md, "48 of 48")
  expect_match(md, "46 of 48")

  old <- step_mfrm_measure(wf, method = "JML", xtreme = .3)
  g <- old$fit
  expect_equal(g$facets, f$facets)
  expect_equal(g$steps, f$steps)
  expect_equal(g$boundary_audit$status, f$boundary_audit$status)
  expect_equal(g$summary$CalibrationRows, 736)
  expect_match(render_mfrm_report(old), "xtreme = 0.3 after calibration", fixed = TRUE)
  adj <- .tidymfrm_cut_decisions(g, 2.5)
  expect_equal(c(adj$PassCount, adj$PassAvailable, adj$Available_ModelSE), c(25, 48, 48))
  expect_identical(adj$CalibrationStatus, "ready")
  expect_identical(adj$InferenceStatus, "review_required")
  expect_identical(adj$PersonIntervalStatus, "review")

  anchored <- step_mfrm_measure(wf, method = "JML", anchors = data.frame(
    Facet = "Person", Level = c("P001", "P003"), Anchor = c(-3, 0)))
  fixed <- .tidymfrm_cut_decisions(anchored$fit, 2.5)
  expect_equal(c(fixed$DecisionEligible, fixed$PassAvailable, fixed$FiniteMeasureCount,
                 fixed$ExtremeResolved, fixed$ExtremeExcluded, fixed$Available_ModelSE),
               c(48, 48, 47, 1, 0, 46))
  expect_match(fixed$InferenceReason, "fixed_by_design")
  expect_match(fixed$InferenceReason, "extreme_person_score")
  p <- plot(anchored$fit, type = "cut_sensitivity", cut_grid = c(2.5, 3))
  expect_match(levels(p$data$Panel)[1], "48 of 48")
  expect_match(levels(p$data$Panel)[2], "46 of 48")
  expect_true(all(attr(p, "cut_table")$PassAvailable == fixed$PassAvailable))
})

test_that("JML resolves endpoint distances and counts every positive-weight rating", {
  d <- load_mfrmr_data("example_core")
  a <- d$Person == "P001"
  b <- d$Person == "P002"
  d$Score[a] <- 1
  d$Score[b] <- 4
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score", method = "JML", xtreme = 1e-13)
  p <- predict(f, type = "probs")
  expect_equal(sum(p[a, ] %*% 0:3) / 1e-13, 1, tolerance = 1e-8)
  expect_equal(sum(p[b, ] %*% 3:0) / 1e-13, 1, tolerance = 1e-8)

  d$W <- ifelse(a | b, 1e-15, 1)
  d$Score[which(a)[1]] <- 2
  m <- fit_mfrm(d, "Person", fs, "Score", method = "MML", weight = "W")
  expect_equal(m$person$ExtremeFlag[1:2], c(0L, 1L))
})

test_that("mixed-method workflow refits use the settings of each estimator", {
  skip_on_cran()
  d <- release_panel()
  people <- data.frame(Person = unique(d$Person), X = seq_along(unique(d$Person)) %% 2)
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  m <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                population_formula = ~X, person_data = people, population_sd = .5))
  j <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML", xtreme = .3)
  for (primary in c("MML", "JML")) {
    other <- setdiff(c("MML", "JML"), primary)
    expect_warning(mixed <- step_mfrm_measure(wf, method = primary, compare_methods = other,
      population_formula = ~X, person_data = people, population_sd = .5, xtreme = .3),
      class = "mfrm_fixed_population_warning")
    expect_equal(as.numeric(logLik(mixed$fit)), if (primary == "MML") m$loglik else j$loglik)
    cmp <- mixed$method_comparison
    expect_equal(cmp$RaterMaxDiff[cmp$Method == other], max(abs(subset(m$facets, Facet == "Rater")$Estimate -
      subset(j$facets, Facet == "Rater")$Estimate)))
  }
})

# Synthetic GMFRM panel used in the November 29 review. Task and rater
# discriminations multiply the full predictor (Uto & Ueno, 2020, equation 9)
# and each rater owns its step ladder.
gmfrm_review_panel <- function(seed = 4121L, n = 110L) {
  set.seed(seed)
  ability <- rnorm(n)
  d <- expand.grid(Person = seq_len(n), Task = paste0("T", 1:3), Rater = paste0("R", 1:3),
                   stringsAsFactors = FALSE)
  task <- match(d$Task, paste0("T", 1:3))
  rater <- match(d$Rater, paste0("R", 1:3))
  slope <- c(.7, 1, 1 / .7)[task] * c(.75, 1, 1.2)[rater]
  location <- ability[d$Person] - c(-.5, .1, .4)[task] - c(.15, .7, 1.25)[rater]
  half_width <- c(.65, .85, 1.05)[rater]
  mass <- cbind(1, exp(slope * (location + half_width)), exp(2 * slope * location))
  prob <- mass / rowSums(mass)
  u <- runif(nrow(d))
  d$Score <- (u > prob[, 1]) + (u > rowSums(prob[, 1:2]))
  d
}

gmfrm_two_family <- function(d, ..., mml_integration = "adaptive") {
  fit_mfrm(d, "Person", c("Task", "Rater"), "Score", model = "GMFRM",
           slope_facet = c("Task", "Rater"), step_facet = "Rater", quad_points = 31L,
           mml_integration = mml_integration, reltol = 1e-10, ...)
}

default_gmfrm <- function() {
  if (is.null(.mfrmr_test_cache$default_gmfrm)) {
    .mfrmr_test_cache$default_gmfrm <- gmfrm_two_family(gmfrm_review_panel())
  }
  .mfrmr_test_cache$default_gmfrm
}

max_prob_change <- function(a, b) max(abs(fitted(a, type = "probs") - fitted(b, type = "probs")))

test_that("baseline linking resolves model aliases before inheriting the specification", {
  skip_on_cran()
  d <- gmfrm_review_panel()
  for (ref in c("Task", "Rater")) {
    base <- gmfrm_two_family(d, slope_reference = ref)
    links <- lapply(list(NULL, "GPCM", "GMFRM", "gmfrm"), function(model)
      anchor_to_baseline(d, base, "Person", c("Task", "Rater"), "Score", model = model,
                         mml_integration = "adaptive", quad_points = 31L)$fit)
    for (linked in links) {
      expect_identical(linked$model, "GPCM")
      expect_identical(linked$encoding$slope_facets, base$encoding$slope_facets)
      expect_identical(linked$encoding$slope_reference, ref)
      expect_identical(linked$encoding$slope_type, base$encoding$slope_type)
      expect_identical(linked$encoding$step_facet, base$encoding$step_facet)
      expect_identical(linked$n_free_par, links[[1]]$n_free_par)
      expect_lt(abs(linked$loglik - base$loglik), 1e-6)
      expect_lt(max_prob_change(linked, base), 1e-6)
    }
  }
  override <- suppressWarnings(anchor_to_baseline(d, base, "Person", c("Task", "Rater"), "Score",
                                                  model = "PCM", step_facet = "Task", anchor_facets = "Task")$fit)
  expect_identical(override$model, "PCM")
  expect_null(override$slopes)
})

test_that("Warm scores follow a change of origin and report failed root searches", {
  # Two equally difficult binary items with unit discrimination: responses 0
  # and 1 have WLE equal to the common difficulty and conditional SE sqrt(2).
  set.seed(19)
  binary <- expand.grid(Item = c("A", "B"), Person = 1:100, stringsAsFactors = FALSE)
  binary$Panel <- "all"
  binary$Score <- rbinom(nrow(binary), 1, plogis(rnorm(100)[binary$Person]))
  one_of_two <- names(which(tapply(binary$Score, binary$Person, sum) == 1))[1L]
  new_person <- data.frame(Person = "new", Item = c("A", "B"), Panel = "all", Score = 0:1)
  for (model in c("RSM", "GMFRM")) {
    for (origin in c(-30, 0, 30)) {
      f <- suppressWarnings(fit_mfrm(binary, "Person", c("Item", "Panel"), "Score", model = model,
        slope_facet = if (model == "GMFRM") "Panel", step_facet = if (model == "GMFRM") "Item",
        anchors = data.frame(Facet = "Item", Level = c("A", "B"), Anchor = origin),
        population_formula = ~1, person_score = "WLE", quad_points = 41L, mml_integration = "fixed"))
      stored <- f$person[f$person$Person == one_of_two, ]
      expect_lt(abs(stored$WLE - origin), 1e-6)
      expect_lt(abs(stored$WLE_SE - sqrt(2)), 1e-6)
      expect_identical(stored$WLEStatus, "converged")
      scored <- predict(f, new_person, type = "wle")
      expect_lt(abs(scored$Estimate - origin), 1e-6)
      expect_lt(abs(scored$SE - sqrt(2)), 1e-6)
      expect_identical(scored$Status, "converged")
      expect_true(all(f$person$WLEStatus == "converged"))
      expect_lt(max(abs(f$person$WLE - f$person$EAP)), 3)
    }
  }
  # Person 1 is ordinary, person 2 has an undefined location, person 3 has
  # only a zero-weight rating, and person 4's root lies beyond any bracket
  # justified by its slope.
  wle <- mfrmr:::mfrm_cpp_fast_wle(4L, 2L, c(0L, 0L, 1L, 1L, 2L, 3L, 3L), c(0L, 1L, 0L, 1L, 1L, 1L, 1L),
    c(1, 1, 1, 1, 0, 1, 1), c(0, 0, NaN, 0, 0, 0, 0), matrix(c(0, 0), 1L), integer(7L), 0L, 1L,
    c(1, 1, 1, 1, 1, 1e-12, 1e-12), 0L)
  expect_equal(wle$theta[1L], 0, tolerance = 1e-10)
  expect_identical(as.integer(wle$status), c(0L, 2L, 1L, 2L))
  expect_true(all(is.na(wle$theta[-1L]) & is.na(wle$se[-1L])))
})

test_that("WLE retains the larger maximum when one rating saturates early", {
  # Two binary observations with very different discriminations.
  a <- c(0.05, 20)
  b <- c(0, 4)
  result <- mfrmr:::mfrm_cpp_fast_wle(
    1L, 2L, c(0L, 0L), c(0L, 0L), c(1, 1), -b, matrix(0, 1, 2),
    c(0L, 0L), 0L, 1L, a, 0L
  )
  # Solve each branch independently using the Bernoulli information.
  target <- function(theta, derivative = TRUE) {
    p <- plogis(a * (theta - b))
    info <- a^2 * p * (1 - p)
    if (derivative) return(-sum(a * p) + sum(a * (1 - 2 * p) * info) / (2 * sum(info)))
    sum(log1p(-p)) + 0.5 * log(sum(info))
  }
  left <- uniroot(target, c(-40, -5), tol = 1e-12)$root
  right <- uniroot(target, c(3.9, 4), tol = 1e-12)$root
  expect_gt(target(right, FALSE), target(left, FALSE))
  expect_identical(result$status, 0L)
  expect_equal(result$theta, right, tolerance = 1e-10)
  p <- plogis(a * (right - b))
  expect_equal(result$se, 1 / sqrt(sum(a^2 * p * (1 - p))), tolerance = 1e-10)
})

test_that("roundoff at the upper endpoint cannot authorize a WLE", {
  a <- c(1, 20)
  w <- c(1e16, 1)
  # In the upper tail, subtracting the mean from one loses a residual
  # that is nonnegligible once weighted. Evaluate the complement directly.
  score <- function(theta) {
    q <- plogis(-a * theta)
    info <- w * a^2 * q * (1 - q)
    sum(w * a * q) + sum(a * (2 * q - 1) * info) / (2 * sum(info))
  }
  center <- log(2e16 + 1)
  expect_gt(score(center - 0.02), 0)
  expect_lt(score(center + 0.02), 0)
  result <- mfrmr:::mfrm_cpp_fast_wle(
    1L, 2L, c(0L, 0L), c(1L, 1L), w, c(0, 0), matrix(0, 1, 2),
    c(0L, 0L), 0L, 1L, a, 0L
  )
  expect_identical(result$status, 3L)
  expect_true(is.na(result$theta) && is.na(result$se))
})

test_that("WLE retains a tie and switches branches on either side", {
  # At this separation the two stationary maxima of the binary
  # weighted likelihood agree to the solver's 1e-10 tolerance.
  run <- function(delta) mfrmr:::mfrm_cpp_fast_wle(
    1L, 2L, c(0L, 0L), c(0L, 0L), c(1, 1), c(0, -(119.83432622315422 + delta)),
    matrix(0, 1, 2), c(0L, 0L), 0L, 1L, c(0.05, 20), 0L)
  tie <- run(0)
  left <- run(1e-7)
  right <- run(-1e-7)
  expect_identical(tie$status, 4L)
  expect_true(is.na(tie$theta) && is.na(tie$se))
  expect_identical(c(left$status, right$status), c(0L, 0L))
  expect_equal(left$theta, -21.972245786, tolerance = 1e-8)
  expect_equal(right$theta, 119.779062451, tolerance = 1e-8)
})

test_that("a step ladder has one owner even with multiple slope families", {
  d <- gmfrm_review_panel(n = 12L)
  fit <- function(..., model = "GMFRM", method = "MML") {
    fit_mfrm(d, "Person", c("Task", "Rater"), "Score",
             model = model, method = method, ...)
  }
  two <- c("Rater", "Task")
  msg <- "`step_facet` must be a single"
  for (owner in list(two, rev(two), character(), NA_character_, " ", 1L)) {
    expect_error(fit(step_facet = owner), msg)
  }
  expect_error(fit(step_facet = two, slope_facet = rev(two), model = "GPCM"), msg)
  expect_error(fit(spec = list(step_facet = two)), msg)
  expect_error(fit(step_facet = two, model = "PCM", method = "JML"), msg)
  expect_error(fit(step_facet = two, model = "PCM", method = "CML"), msg)
})

test_that("declared support keeps a shared GMFRM step ladder shared", {
  d <- gmfrm_review_panel()
  shared <- function(data = d, ...) fit_mfrm(data, "Person", c("Task", "Rater"), "Score", model = "GMFRM",
    slope_facet = "Rater", step_facet = "Common", quad_points = 31L, mml_integration = "fixed", ...)
  support <- data.frame(Level = "Common", Min = 0, Max = 2)
  base <- shared()
  declared <- shared(category_support = support)
  expect_null(declared$encoding$step_facet)
  expect_identical(declared$encoding$n_step_groups, 1L)
  expect_identical(declared$n_free_par, base$n_free_par)
  expect_lt(abs(declared$loglik - base$loglik), 1e-6)
  expect_lt(max_prob_change(declared, base), 1e-6)
  batch <- mfrm_batch_fit(list(d, d), "Person", c("Task", "Rater"), "Score", model = "GPCM",
    slope_facet = "Rater", step_facet = "Common", category_support = support,
    quad_points = 31L, mml_integration = "fixed")
  for (b in batch) expect_lt(abs(b$loglik - base$loglik), 1e-6)
  expect_error(shared(category_support = transform(support, Max = 1)), "violates declared `category_support`")
  # Facet-specific mixed rubric: task T1 is scored 0-1 and the others 0-2.
  mixed <- transform(d, Score = ifelse(Task == "T1", pmin(Score, 1L), Score))
  by_task <- function(...) fit_mfrm(mixed, "Person", c("Task", "Rater"), "Score", model = "GMFRM",
    slope_facet = "Rater", step_facet = "Task", quad_points = 31L, mml_integration = "fixed", ...)
  fitted_support <- by_task(category_support = data.frame(Level = paste0("T", 1:3), Min = 0, Max = c(1, 2, 2)))
  expect_identical(fitted_support$encoding$step_facet, "Task")
  expect_identical(fitted_support$encoding$step_cat_max, c(1L, 2L, 2L))
  expect_true(mfrmr:::.mfrm_readiness(fitted_support)$ready)
})

# Adjacent-category probabilities from public parameter tables, computed
# independently of the engine. With D = 1 and full-predictor slopes this is
# equation (9) in Uto and Ueno (2020). Their Appendix uses D = 1.7.
scaled_logit_probs <- function(tab, d, theta, D = 1, ability_only = FALSE,
                               step_facet = NULL, step_owners = "Common") {
  slope <- rep(1, nrow(d))
  if (!is.null(tab$slopes)) for (f in unique(tab$slopes$Facet)) {
    s <- tab$slopes[tab$slopes$Facet == f, ]
    slope <- slope * s$Estimate[match(d[[f]], s$Level)]
  }
  location <- rep(0, nrow(d))
  for (f in unique(tab$facets$Facet)) {
    l <- tab$facets[tab$facets$Facet == f, ]
    i <- match(d[[f]], l$Level)
    location <- location - l$Sign[i] * l$Estimate[i]
  }
  owner <- if (is.null(step_facet)) rep(1L, nrow(d)) else match(d[[step_facet]], step_owners)
  steps <- tab$step_cumulative[owner, , drop = FALSE]
  k <- seq_len(ncol(steps)) - 1L
  u <- if (ability_only) D * (outer(slope * theta - location, k) - steps) else
    D * slope * (outer(theta - location, k) - steps)
  p <- exp(u - apply(u, 1, max))
  p / rowSums(p)
}

gmfrm_eq9_probs <- function(fit, d, theta) {
  scaled_logit_probs(fit, d, theta, step_facet = fit$encoding$step_facet,
                     step_owners = fit$encoding$step_owners)
}

# Marginal log likelihood by dense grid integration over N(mu, sigma).
gmfrm_marginal_loglik <- function(fit, d, mu, sigma, rescale = 1) {
  grid <- seq(-9, 9, length.out = 3001)
  w <- dnorm(grid) * diff(grid[1:2])
  person <- match(d$Person, unique(d$Person))
  scaled <- fit
  scaled$slopes$Estimate <- fit$slopes$Estimate / rescale
  scaled$facets$Estimate <- fit$facets$Estimate * rescale
  scaled$step_cumulative <- fit$step_cumulative * rescale
  # At fixed theta the probability of an observed score depends only on
  # task and rater. Restore every rating in input order before summation.
  cell <- interaction(d$Task, d$Rater, d$Score, drop = TRUE)
  first <- match(levels(cell), cell)
  rows <- d[rep(first, times = length(grid)), , drop = FALSE]
  theta <- rep(rescale * (mu + sigma * grid), each = length(first))
  p <- gmfrm_eq9_probs(scaled, rows, theta)
  log_p <- matrix(log(p[cbind(seq_len(nrow(rows)), rows$Score + 1L)]), nrow = length(first))
  log_lik <- rowsum(log_p[as.integer(cell), , drop = FALSE], person)
  peak <- apply(log_lik, 1, max)
  sum(peak + log(exp(log_lik - peak) %*% w))
}

test_that("two-family GMFRM anchors set facet origins on the full-predictor scale", {
  d <- gmfrm_review_panel()
  for (integration in c("auto", "adaptive")) {
    base <- if (integration == "adaptive") default_gmfrm() else gmfrm_two_family(d, mml_integration = "auto")
    theta <- base$person$Estimate[match(d$Person, base$person$Person)]
    expect_lt(max(abs(gmfrm_eq9_probs(base, d, theta) - fitted(base, type = "probs"))), 1e-10)
    task <- subset(base$facets, Facet == "Task")
    rater <- subset(base$facets, Facet == "Rater")
    one <- data.frame(Facet = "Task", Level = task$Level[1L], Anchor = task$Estimate[1L])
    at_fit <- gmfrm_two_family(d, anchors = one, mml_integration = integration)
    expect_identical(at_fit$n_free_par, 13L)
    expect_identical(at_fit$n_free_par, base$n_free_par)
    expect_lt(abs(at_fit$loglik - base$loglik), 1e-6)
    expect_lt(max_prob_change(at_fit, base), 1e-6)
    expect_identical(at_fit$encoding$scale_unit$sources, "slope_geometric_mean")
    # A uniform change of origin moves the cohort and leaves the likelihood,
    # whether the anchor sits on the reference or the free-slope facet.
    origins <- list(one, data.frame(Facet = "Rater", Level = rater$Level[1L], Anchor = rater$Estimate[1L]))
    if (!mfrmr_full_regression()) origins <- origins[if (integration == "auto") 1L else 2L]
    for (anchors in origins) {
      fitted_origin <- if (identical(anchors, one)) at_fit else
        gmfrm_two_family(d, anchors = anchors, mml_integration = integration)
      shifted <- gmfrm_two_family(d, anchors = transform(anchors, Anchor = Anchor + .5), mml_integration = integration)
      for (linked in list(fitted_origin, shifted)) {
        expect_lt(abs(linked$loglik - base$loglik), 1e-6)
        expect_lt(max_prob_change(linked, base), 1e-6)
      }
      expect_equal(unname(shifted$population$coefficients),
                   unname(fitted_origin$population$coefficients) + .5, tolerance = 1e-4)
    }
    if (!mfrmr_full_regression() && integration == "auto") next
    group <- data.frame(Facet = "Task", Level = task$Level[1:2], Group = "G",
                        GroupValue = mean(task$Estimate[1:2]))
    grouped <- gmfrm_two_family(d, group_anchors = group, mml_integration = integration)
    expect_lt(abs(grouped$loglik - base$loglik), 1e-6)
    open <- gmfrm_two_family(d, anchors = one, noncenter_facet = c("Task", "Rater"), mml_integration = integration)
    expect_identical(open$n_free_par, 13L)
    expect_lt(abs(open$loglik - base$loglik), 1e-6)
  }
  # All task levels: distinct anchors fix the unit, so the non-reference slope
  # family is released and the cohort SD is estimated.
  all_tasks <- data.frame(Facet = "Task", Level = task$Level, Anchor = task$Estimate)
  complete <- gmfrm_two_family(d, anchors = all_tasks)
  expect_lt(abs(complete$loglik - base$loglik), 1e-6)
  expect_lt(max_prob_change(complete, base), 1e-6)
  expect_identical(complete$encoding$scale_unit$sources, "anchors")
  expect_identical(complete$encoding$scale_unit$released_slope_family, "Rater")
  expect_equal(complete$population$sigma, 1, tolerance = 1e-4)
  # Two anchors define the unit, so doubling their difference rescales the fit.
  wide <- gmfrm_two_family(d, anchors = transform(all_tasks[1:2, ], Anchor = 2 * Anchor))
  expect_lt(abs(wide$loglik - base$loglik), 1e-6)
  expect_equal(wide$population$sigma, 2, tolerance = 1e-3)
  # Spacing that no rescaling reproduces is a substantive restriction.
  bent <- gmfrm_two_family(d, anchors = transform(all_tasks, Anchor = Anchor + c(.5, -.5, 0)))
  expect_lt(bent$loglik, base$loglik - .01)
  legacy <- gmfrm_two_family(d, anchors = one, centering_scope = "remainder")
  expect_lt(abs(sum(subset(legacy$facets, Facet == "Task")$Estimate[2:3])), 1e-8)
  expect_warning(fixed <- gmfrm_two_family(d, anchors = one, population_sd = 1), "restricts the cohort location")
  expect_lt(fixed$loglik, base$loglik - 1)
})

test_that("an unidentified GMFRM scale is rejected before optimization", {
  d <- gmfrm_review_panel(1L)
  free_scale <- function(...) fit_mfrm(d, "Person", c("Task", "Rater"), "Score", model = "GPCM",
    slope_facet = "Rater", step_facet = "Rater", gpcm_mml_identification = "unconstrained_slopes",
    quad_points = 41L, ...)
  for (type in c("full_predictor", "ability_only")) {
    for (integration in c("auto", "fixed", "adaptive")) {
      expect_error(free_scale(population_formula = ~1, slope_type = type, mml_integration = integration),
                   "scale is not identified")
    }
    expect_error(mfrm_batch_fit(list(d, d), "Person", c("Task", "Rater"), "Score", model = "GPCM",
      slope_facet = "Rater", step_facet = "Rater", gpcm_mml_identification = "unconstrained_slopes",
      population_formula = ~1, slope_type = type), "scale is not identified")
  }
  # Positive controls: free slopes on a fixed cohort, and geometric-mean-one
  # slopes with a free cohort SD. With the cohort mean fixed, a noncentered
  # rater facet carries the overall location.
  fixed_cohort <- free_scale(mml_integration = "fixed", noncenter_facet = "Rater")
  expect_true(mfrmr:::.mfrm_readiness(fixed_cohort)$ready)
  expect_lt(max(fixed_cohort$slopes$ModelSE), 1)
  gm_one <- fit_mfrm(d, "Person", c("Task", "Rater"), "Score", model = "GPCM", slope_facet = "Rater",
    step_facet = "Rater", population_formula = ~1, quad_points = 41L, mml_integration = "fixed")
  expect_true(mfrmr:::.mfrm_readiness(gm_one)$ready)
  expect_lt(abs(fixed_cohort$loglik - gm_one$loglik), 1e-4)
  # The rejected direction is exact: doubling ability mean and SD, locations
  # and steps while halving the slopes leaves the marginal likelihood unchanged.
  ll <- gmfrm_marginal_loglik(fixed_cohort, d, 0, 1)
  expect_lt(abs(ll - fixed_cohort$loglik), 1e-4)
  expect_lt(abs(gmfrm_marginal_loglik(fixed_cohort, d, 0, 1, rescale = 2) - ll), 1e-8)
  # Distinct anchors identify the unit even with free slopes and SD.
  loc <- subset(fixed_cohort$facets, Facet == "Task")
  anchored <- free_scale(population_formula = ~1, mml_integration = "fixed",
    anchors = data.frame(Facet = "Task", Level = loc$Level, Anchor = loc$Estimate))
  expect_identical(anchored$encoding$scale_unit$sources, "anchors")
  expect_lt(abs(anchored$loglik - fixed_cohort$loglik), 1e-4)
})

test_that("linking a new rater panel keeps the baseline scale unit", {
  skip_on_cran()
  wave <- function(seed, raters, slope, n = 400L) {
    set.seed(seed)
    ability <- rnorm(n)
    d <- expand.grid(Person = paste0(seed, "_", seq_len(n)), Task = paste0("T", 1:4), Rater = raters,
                     stringsAsFactors = FALSE)
    person <- match(d$Person, unique(d$Person))
    a <- slope[match(d$Rater, raters)]
    eta <- ability[person] - c(-.6, -.1, .2, .5)[match(d$Task, paste0("T", 1:4))] -
      c(-.3, 0, .3)[match(d$Rater, raters)]
    mass <- cbind(1, exp(a * (eta + .8)), exp(2 * a * eta))
    p <- mass / rowSums(mass)
    u <- runif(nrow(d))
    d$Score <- (u > p[, 1]) + (u > rowSums(p[, 1:2]))
    d
  }
  first <- wave(1L, paste0("R", 1:3), c(.75, 1, 1.2))
  base <- fit_mfrm(first, "Person", c("Task", "Rater"), "Score", model = "GMFRM", slope_facet = "Rater",
                   step_facet = "Common", population_formula = ~1, quad_points = 31L)
  second <- wave(2L, paste0("N", 1:3), c(1.3, 1.5, 1.7))
  link <- function(...) suppressWarnings(anchor_to_baseline(second, base, "Person", c("Task", "Rater"), "Score",
    anchor_facets = "Task", quad_points = 31L, population_formula = ~1, ...)$fit)
  linked <- link()
  expect_identical(linked$encoding$scale_unit$sources, "anchors")
  expect_lt(abs(linked$population$sigma - base$population$sigma), .15)
  expect_gt(exp(mean(log(linked$slopes$Estimate))), 1.3)
  # The former geometric-mean-one unit remains available and redefines the scale.
  constrained <- link(spec = list(gpcm_scale_unit = "constraints"))
  expect_identical(constrained$encoding$scale_unit$sources, c("anchors", "slope_geometric_mean"))
  expect_gt(constrained$population$sigma, base$population$sigma + .3)
  expect_lt(constrained$loglik, linked$loglik)
})

test_that("joint GMFRM uses the anchor unit and retains explicitly requested slope constraints", {
  d <- gmfrm_review_panel()
  jml <- function(...) fit_mfrm(d, "Person", c("Task", "Rater"), "Score", model = "GPCM", method = "JML",
    slope_facet = "Rater", step_facet = "Common", ...)
  base <- jml()
  task <- subset(base$facets, Facet == "Task")
  a <- data.frame(Facet = "Task", Level = task$Level, Anchor = task$Estimate)
  first <- jml(anchors = a)
  doubled <- jml(anchors = transform(a, Anchor = 2 * Anchor))
  expect_identical(doubled$encoding$scale_unit$sources, "anchors")
  expect_lt(abs(first$loglik - doubled$loglik), 1e-6)
  expect_equal(doubled$slopes$Estimate, first$slopes$Estimate / 2, tolerance = 1e-5)
  expect_equal(doubled$slopes$ModelSE, first$slopes$ModelSE / 2, tolerance = 1e-5)
  expect_equal(fitted(first, type = "probs"), fitted(doubled, type = "probs"), tolerance = 1e-5)
  batch <- mfrm_batch_fit(d, "Person", c("Task", "Rater"), "Score", score_matrix = cbind(d$Score),
    model = "GMFRM", method = "JML", slope_facet = "Rater", step_facet = "Common",
    anchors = transform(a, Anchor = 2 * Anchor))
  expect_equal(batch[[1L]]$slopes$Estimate, doubled$slopes$Estimate)
  legacy <- jml(anchors = transform(a, Anchor = 2 * Anchor), spec = list(gpcm_scale_unit = "constraints"))
  expect_identical(legacy$encoding$scale_unit$sources, c("anchors", "slope_geometric_mean"))
  expect_lt(legacy$loglik, doubled$loglik - 1)
})

test_that("readiness withholds a numerically unidentified GMFRM unit", {
  d <- gmfrm_review_panel(1L)
  fit <- fit_mfrm(d, "Person", c("Task", "Rater"), "Score", model = "GPCM", slope_facet = "Rater",
    step_facet = "Rater", population_formula = ~1, quad_points = 41L, mml_integration = "fixed")
  expect_true(mfrmr:::.mfrm_readiness(fit)$ready)
  # Inflating the log-slope and log-SD block keeps the information matrix
  # positive definite but leaves a ridge like the former free-scale fits.
  flat <- fit
  scale <- grepl("^LogSlope:|^Pop:log_sd$", rownames(flat$xi_covariance_model))
  flat$xi_covariance_model[scale, scale] <- flat$xi_covariance_model[scale, scale] * 1e4
  readiness <- mfrmr:::.mfrm_readiness(flat)
  expect_false(readiness$ready)
  expect_true("scale_weakly_identified" %in% readiness$reason_codes)
  expect_false("structural_information_unavailable" %in% readiness$reason_codes)
})

test_that("facet and slope priors move with the anchored origin and scale unit", {
  skip_on_cran()
  d <- release_panel()
  fit <- function(...) suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    quad_points = 41L, mml_integration = "fixed", facet_shrinkage = "laplace", facet_prior_sd = 1, ...))
  base <- fit()
  r <- subset(base$facets, Facet == "Rater")
  a <- data.frame(Facet = "Rater", Level = r$Level[1:3], Anchor = r$Estimate[1:3])
  at_fit <- fit(anchors = a)
  expect_identical(at_fit$encoding$facet_prior_centered, c(1L, 0L))
  for (shift in c(.5, 30)) {
    moved <- fit(anchors = transform(a, Anchor = Anchor + shift))
    expect_lt(abs(moved$loglik - at_fit$loglik), 1e-6)
    expect_lt(max_prob_change(moved, at_fit), 1e-6)
    expect_equal(moved$person$Estimate, at_fit$person$Estimate + shift, tolerance = 1e-5)
  }
  # Unanchored facets keep the zero centre of their sum-to-zero constraint.
  expect_identical(base$encoding$facet_prior_centered, c(0L, 0L))
  expect_lt(abs(fit()$loglik - base$loglik), 1e-10)
  # Slopes are shrunk toward their family's geometric mean, so a change of
  # unit carried by distinct anchors rescales the slopes exactly.
  g <- gmfrm_review_panel()
  one <- function(...) suppressWarnings(fit_mfrm(g, "Person", c("Task", "Rater"), "Score", model = "GMFRM",
    slope_facet = "Rater", step_facet = "Rater", quad_points = 31L, mml_integration = "fixed",
    slope_prior_sd = .3, ...))
  gm <- one()
  task <- subset(gm$facets, Facet == "Task")
  unit1 <- one(anchors = data.frame(Facet = "Task", Level = task$Level, Anchor = task$Estimate))
  unit2 <- one(anchors = data.frame(Facet = "Task", Level = task$Level, Anchor = 2 * task$Estimate))
  expect_lt(abs(unit1$loglik - gm$loglik), 1e-6)
  expect_lt(abs(unit2$loglik - unit1$loglik), 1e-6)
  expect_lt(max_prob_change(unit2, unit1), 1e-6)
  expect_equal(unit2$slopes$Estimate, unit1$slopes$Estimate / 2, tolerance = 1e-5)
})

test_that("normal-metric reports reproduce the fitted probabilities", {
  d <- gmfrm_review_panel()
  check <- function(fit, conv, D, ability_only = FALSE) {
    theta <- conv$person$Estimate[match(d$Person, conv$person$Person)]
    p <- scaled_logit_probs(conv, d, theta, D = D, ability_only = ability_only,
                            step_facet = fit$encoding$step_facet, step_owners = fit$encoding$step_owners)
    expect_lt(max(abs(p - fitted(fit, type = "probs"))), 1e-10)
  }
  base <- default_gmfrm()
  expect_identical(base$encoding$step_facet, "Rater")
  expect_identical(base$encoding$slope_reference, "Task")
  expect_identical(base$encoding$slope_type, "full_predictor")
  expect_equal(sum(base$facets$Estimate[base$facets$Facet == "Task"]), 0, tolerance = 1e-10)
  expect_equal(as.numeric(tapply(base$steps$Estimate, base$steps$ScaleLevel, sum)),
               rep(0, 3), tolerance = 1e-10)
  for (D in c(1.7, 1.702)) {
    ability <- mfrmr:::.mfrm_convert_metric(base, constant = D)
    expect_s3_class(ability, "mfrm_metric_conversion")
    expect_identical(ability$slope_family, "Rater")
    check(base, ability, D)
    expect_equal(ability$person$Estimate, base$person$Estimate)
    expect_equal(ability$facets$Estimate, base$facets$Estimate)
    rater <- ability$slopes$Facet == "Rater"
    expect_equal(ability$slopes$Estimate[rater], base$slopes$Estimate[rater] / D)
    expect_equal(ability$slopes$ModelSE[rater], base$slopes$ModelSE[rater] / D)
    expect_equal(exp(mean(log(ability$slopes$Estimate[!rater]))), 1, tolerance = 1e-8)
    slopes <- mfrmr:::.mfrm_convert_metric(base, constant = D, preserve = "slopes")
    check(base, slopes, D)
    expect_equal(slopes$slopes$Estimate, base$slopes$Estimate)
    expect_equal(slopes$person$ModelSE, base$person$ModelSE / D)
    expect_equal(slopes$facets$Estimate, base$facets$Estimate / D)
    expect_equal(slopes$population$sigma, base$population$sigma / D)
  }
  ability_only <- fit_mfrm(d, "Person", c("Task", "Rater"), "Score", model = "GPCM", slope_facet = "Rater",
    step_facet = "Rater", slope_type = "ability_only", quad_points = 31L, mml_integration = "fixed")
  for (keep in c("ability", "slopes")) {
    check(ability_only, mfrmr:::.mfrm_convert_metric(ability_only, preserve = keep), 1.7, ability_only = TRUE)
  }
  rasch <- readRDS(test_path("fixtures", "tam-population-RSM.rds"))$ratings
  rsm <- fit_mfrm(rasch, "Person", c("Rater", "Criterion"), "Score")
  expect_error(mfrmr:::.mfrm_convert_metric(rsm), "preserve = \"slopes\"")
  normal <- mfrmr:::.mfrm_convert_metric(rsm, preserve = "slopes")
  expect_equal(normal$population$sigma, rsm$population$sigma / 1.7)
  expect_equal(unname(normal$population$coefficients), unname(rsm$population$coefficients) / 1.7)
  expect_equal(normal$population$table$ModelSE, rsm$population$table$ModelSE / 1.7)
  theta <- normal$person$Estimate[match(rasch$Person, normal$person$Person)]
  p <- scaled_logit_probs(normal, rasch, theta, D = 1.7)
  expect_lt(max(abs(p - fitted(rsm, type = "probs"))), 1e-10)
  expect_output(print(normal), "D = 1.7")
  expect_error(mfrmr:::.mfrm_convert_metric(rsm, constant = 0, preserve = "slopes"), "positive")
})

test_that("linking preserves independently specified slope settings and the common rubric", {
  skip_on_cran()
  d <- gmfrm_review_panel()
  d$Score[d$Task == "T1"] <- pmin(d$Score[d$Task == "T1"], 1L)
  support <- data.frame(Level = paste0("T", 1:3), Min = 0L, Max = c(1L, 2L, 2L))
  families <- c("Task", "Rater")
  base <- fit_mfrm(d, "Person", families, "Score", model = "GMFRM", slope_facet = families,
    slope_reference = "Rater", slope_type = "ability_only", step_facet = "Task", category_support = support)
  link <- function(data = d, ...) anchor_to_baseline(data, base, "Person", families, "Score",
    anchor_facets = "Rater", ...)$fit
  implied <- link()
  repeated <- link(slope_facet = families)
  explicit <- link(spec = list(slope_facet = families, step_facet = "Task", slope_reference = "Rater",
                               slope_type = "ability_only", category_support = support))
  for (f in list(implied, repeated)) {
    expect_identical(f$encoding$slope_type, "ability_only")
    expect_identical(f$encoding$slope_reference, "Rater")
    expect_identical(f$encoding$step_cat_max, c(1L, 2L, 2L))
    expect_lt(max_prob_change(f, explicit), 1e-9)
  }
  expect_identical(link(slope_type = "full_predictor")$encoding$slope_type, "full_predictor")
  changed <- d
  changed$Score[which(d$Task == "T1")[1L]] <- 2L
  expect_error(link(changed), "violates declared")
  expect_equal(link(changed, category_support = transform(support, Max = 2L))$encoding$step_cat_max, rep(2, 3))
  turnover <- transform(d, Task = ifelse(Task == "T2", "New", Task))
  f <- link(turnover)
  expect_equal(f$encoding$step_cat_max[match(c("T1", "New"), f$encoding$step_owners)], c(1L, 2L))
  default <- default_gmfrm()
  expect_identical(default$encoding$slope_reference, "Task")
  default$encoding$slope_reference <- NULL  # Earlier saved fits kept the implicit reference as NULL.
  older <- anchor_to_baseline(gmfrm_review_panel(), default, "Person", families, "Score",
    slope_facet = rev(families))$fit
  expect_identical(older$encoding$slope_reference, "Task")
})

test_that("fixed GMFRM cohorts disclose simultaneous facet location constraints", {
  skip_on_cran()
  d <- gmfrm_review_panel(1L)
  for (mode in c("fixed_standard_normal", "unconstrained_slopes")) {
    args <- list(person = "Person", facets = c("Task", "Rater"), score = "Score", model = "GPCM",
      slope_facet = "Rater", step_facet = "Common", gpcm_mml_identification = mode,
      quad_points = 41L, mml_integration = "fixed")
    expect_warning(f <- do.call(fit_mfrm, c(list(data = d), args)), "facet origins are also constrained")
    expect_warning(b <- do.call(mfrm_batch_fit, c(list(data = list(d), return_fits = FALSE), args)),
                   "facet origins are also constrained")
    expect_match(summary(f)$population$fixed_assumption$note, "fixed cohort mean")
    expect_identical(attr(b, "fixed_population"), f$population$fixed_assumption)
    expect_no_warning(free <- do.call(fit_mfrm, c(list(data = d, noncenter_facet = "Task"), args)))
    expect_gt(free$loglik, f$loglik + 1)
  }
})

test_that("joint slopes on a fixed unit have analytic interior and boundary controls", {
  joint <- function(n_easy, extreme = FALSE) {
    d <- expand.grid(Item = c("A", "B"), Person = 1:12)
    d$Rater <- "R"
    d$Score <- if (extreme) as.integer(d$Person > 6L) else as.integer((d$Item == "A") == (d$Person <= n_easy))
    suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Item"), "Score", model = "GMFRM",
      method = "JML", slope_facet = "Rater", step_facet = "Common",
      anchors = data.frame(Facet = "Item", Level = c("A", "B"), Anchor = c(-1, 1)), reltol = 1e-12))
  }
  # Each mixed pair has theta = 0. Its profiled log likelihood is twice
  # the binomial log likelihood for p = plogis(alpha), with alpha > 0.
  f <- joint(9)
  expect_true(f$readiness$ready)
  expect_equal(f$slopes$Estimate, log(3), tolerance = 1e-6)
  expect_equal(f$slopes$ModelSE, 1 / sqrt(24 * .75 * .25), tolerance = 1e-6)
  expect_equal(f$loglik, 2 * (9 * log(.75) + 3 * log(.25)), tolerance = 1e-8)
  boundary <- joint(0)
  expect_false(boundary$readiness$ready)
  expect_true(is.na(boundary$slopes$ModelSE))
  expect_lt(abs(boundary$loglik - 24 * log(.5)), .001)
  flat <- joint(0, extreme = TRUE)
  expect_false(flat$readiness$ready)
  expect_true(is.na(flat$slopes$ModelSE))
})

test_that("three- and five-category joint slopes distinguish a finite fit from two boundaries", {
  for (top in c(2L, 4L)) {
    categories <- 0:top
    counts <- 2^categories
    easy <- rep(categories, counts)
    hard <- top - easy
    joint <- function(first, second) {
      ratings <- data.frame(Person = rep(seq_along(first), 2), Rater = "R",
        Item = rep(c("A", "B"), each = length(first)), Score = c(first, second))
      suppressWarnings(fit_mfrm(ratings, "Person", c("Rater", "Item"), "Score",
        model = "GMFRM", method = "JML", slope_facet = "Rater", step_facet = "Common",
        rating_min = 0, rating_max = top, reltol = 1e-12,
        anchors = data.frame(Facet = "Item", Level = c("A", "B"), Anchor = c(-1, 1)),
        step_constraints = data.frame(Level = "shared", From = categories[-length(categories)],
                                      To = categories[-1], Value = 0)))
    }

    # Complementary responses fix each profiled ability at zero. On item A
    # P(k) is proportional to exp(slope * k), so counts 1, 2, 4, ... give log(2).
    p <- counts / sum(counts)
    information <- 2 * length(easy) * sum(p * (categories - sum(categories * p))^2)
    interior <- joint(easy, hard)
    expect_true(interior$readiness$ready)
    expect_equal(interior$loglik, 2 * sum(counts * log(p)), tolerance = 1e-8)
    expect_equal(interior$slopes$Estimate, log(2), tolerance = 1e-6)
    expect_equal(interior$slopes$ModelSE, 1 / sqrt(information), tolerance = 1e-6)

    # Reversing the items puts the supremum at slope zero (uniform categories).
    zero <- joint(hard, easy)
    expect_lt(abs(zero$loglik + 2 * length(easy) * log(top + 1)), 0.001)
    # All-minimum and all-maximum totals leave no active persons for joint calibration.
    flat <- joint(c(0L, top), c(0L, top))
    expect_equal(flat$loglik, 0)
    for (fit in list(zero, flat)) {
      expect_false(fit$readiness$ready)
      expect_true("structural_information_unavailable" %in% fit$readiness$reason_codes)
      expect_true(is.na(fit$slopes$ModelSE))
      expect_warning(ci <- confint(fit, component = "slopes"), class = "mfrm_interval_warning")
      expect_true(all(is.na(ci)))
      expect_true("structural_information_unavailable" %in% attr(ci, "reason_code"))
    }
  }
})

test_that("metric conversion retains joint interaction estimates, signs and uncertainty", {
  d <- release_panel()
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    facet_interactions = list(c("Rater", "Criterion")), positive_facets = "Rater")
  expect_true(fit$readiness$ready)
  m <- mfrmr:::.mfrm_convert_metric(fit, preserve = "slopes")
  j <- m$interactions
  expect_equal(j$Estimate, fit$interactions$Estimate / 1.7)
  expect_equal(j$ModelSE, fit$interactions$ModelSE / 1.7)
  expect_equal(j$SandwichSE, fit$interactions$SandwichSE / 1.7)
  expect_equal(j$z, fit$interactions$z)
  expect_true(all(j$Sign == 1))
  ix <- match(paste(d$Rater, d$Criterion), paste(j$LevelA, j$LevelB))
  theta <- m$person$Estimate[match(d$Person, m$person$Person)]
  p <- scaled_logit_probs(m, d, theta + j$Sign[ix] * j$Estimate[ix], D = 1.7)
  expect_lt(max(abs(p - fitted(fit, type = "probs"))), 1e-10)
})

test_that("drift alignment uses a common GMFRM unit for estimates, covariance and flags", {
  skip_on_cran()
  fit <- function(d, k) fit_mfrm(d, "Person", c("Task", "Rater"), "Score", model = "GMFRM",
    slope_facet = "Rater", step_facet = "Common", mml_integration = "adaptive", quad_points = 31L,
    reltol = 1e-10, anchors = data.frame(Facet = "Task", Level = paste0("T", 1:3), Anchor = k*c(-.5,.1,.4)))
  a <- fit(gmfrm_review_panel(4121L), 1)
  d <- transform(gmfrm_review_panel(4122L), Person = paste0("new", Person))
  b <- fit(d, 1)
  doubled <- fit(d, 2)
  screen <- function(x, ...) detect_anchor_drift(list(A = a, B = x), facets = "Rater", ...)$table
  for (align in c("none", "mean", "median")) {
    same <- screen(b, alignment = align)
    new <- screen(doubled, alignment = align)
    expect_true(all(new$UnitFactor == .5))
    expect_equal(new[c("Drift", "EstWaveAligned", "SE", "z")],
                 same[c("Drift", "EstWaveAligned", "SE", "z")], tolerance = 1e-5)
    expect_identical(new$Flagged, same$Flagged)
  }
  expect_error(screen(doubled, unit_factors = c(1, 1)), "incompatible spacings")
  expect_error(screen(doubled, unit_factors = c(A = 1, wrong = .5)), "wave names")
  expect_equal(screen(doubled, unit_factors = c(B = .5, A = 1))$Drift, screen(b)$Drift, tolerance = 1e-5)
  free <- gmfrm_two_family(d)
  expect_error(detect_anchor_drift(list(free, free)), "unit_factors")
  explicit <- detect_anchor_drift(list(free, free), unit_factors = c(1, 1))$table
  expect_true(all(explicit$Status == "cross_wave_covariance_unavailable"))
})
