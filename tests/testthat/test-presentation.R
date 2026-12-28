presentation_fit <- function(name) {
  fit <- readRDS(system.file("examples", name, package = "mfrmr"))
  if (name == "measurement-fits.rds") fit$gpcm else fit$fit
}

presentation_layer <- function(p, geom) {
  Filter(function(layer) inherits(layer$geom, geom), p$layers)[[1L]]$data
}

test_that("legend titles can be edited without replacing the scales", {
  skip_on_cran()
  f <- presentation_fit("core-jml.rds")
  p <- plot(f, "category_curves")
  edited <- p + ggplot2::labs(colour = "Score", shape = "Score", linetype = "Score")
  for (key in c("colour", "shape", "linetype")) {
    expect_identical(p$labels[[key]], "Category")
    expect_identical(edited$labels[[key]], "Score")
    expect_true(inherits(edited$scales$get_scales(key)$name, "waiver"))
  }
  expect_identical(attr(edited, "mfrm_notes"), attr(p, "mfrm_notes"))
  expect_equal(ggplot2::ggplot_build(edited)$data, ggplot2::ggplot_build(p)$data)
  ranges <- plot(f, "fit_sensitivity")
  expect_null(ranges$labels$colour)
  renamed <- ranges + ggplot2::labs(colour = "Direction", shape = "Direction")
  expect_identical(attr(renamed, "sensitivity_table"), attr(ranges, "sensitivity_table"))
  expect_true(inherits(renamed$scales$get_scales("colour")$name, "waiver"))
})

test_that("person estimates stay visible when Infit or interval estimates are unavailable", {
  f <- presentation_fit("core-jml.rds")
  expect_equal(nlevels(plot(f, "persons")$data$Band), 2L)
  f$person$InfitMnSq[1:4] <- c(NA, Inf, 1.30, 1.31)
  f$person$RealSE[1:2] <- c(Inf, NA)
  p <- plot(f, "persons", palette = "monochrome")
  expect_equal(as.character(p$data$Band[1:4]),
               c("Infit unavailable", "Infit unavailable", "Infit MnSq <= 1.30", "Infit MnSq > 1.30"))
  expect_true(all(is.na(p$data$Low[1:2]) & is.na(p$data$High[1:2])))
  expect_equal(p$data$High[3], f$person$Estimate[3] + qnorm(.975) * f$person$RealSE[3])
  f$person$RealSE[4] <- 0
  custom <- plot(f, "persons", level = .89)
  expect_match(custom$labels$x, "89%")
  expect_equal(custom$data$Low, unname(confint(f, "person", level = .89, se_type = "real")[, 1]))
  expect_true(is.na(custom$data$High[4]))
  expect_error(plot(f, "persons", level = 1), "strictly between")
  expect_true(any(grepl("Infit unavailable for 2 of 48", attr(p, "mfrm_notes"))))
  expect_true(any(grepl("intervals unavailable for 2 of 48", attr(p, "mfrm_notes"))))
  expect_null(p$labels$caption)
  points <- ggplot2::ggplot_build(p)$data[[2L]]
  expect_equal(nrow(points), 48L)
  expect_equal(length(unique(points$shape[1:4])), 3L)
  f$person$RealSE[] <- NA_real_
  q <- plot(f, "persons", show_notes = TRUE)
  expect_false(grepl("CI", q$labels$x))
  expect_match(q$labels$caption, "intervals unavailable for 48 of 48")
  expect_no_warning(ggplot2::ggplotGrob(q))
})

test_that("QC uses the plotted statistic and retains panels with no usable rows", {
  f <- presentation_fit("core-jml.rds")
  f$person$InfitMnSq[1:2] <- c(NA, Inf)
  f$person$OutfitMnSq[1:3] <- c(1.50, 1.51, NA)
  p <- plot(f, "qc")
  rows <- subset(p$data, Panel == "2. Person Outfit MnSq")
  expect_equal(rows$X, f$person$Estimate[-3L])
  expect_equal(rows$Y, f$person$OutfitMnSq[-3L])
  expect_equal(as.character(rows$Status[1:2]), c("Within Reference", "Flagged"))
  f$person$InfitMnSq[] <- NA_real_
  f$person$Estimate[4] <- NA_real_
  f$facets$InfitMnSq[] <- NA_real_
  q <- plot(f, "qc")
  expect_equal(sum(q$data$Panel == "2. Person Outfit MnSq"), 46L)
  expect_true(any(grepl("46 of 48 persons", attr(q, "mfrm_notes"))))
  f$person$OutfitMnSq[] <- NA_real_
  empty <- plot(f, "qc")
  expect_equal(nrow(ggplot2::ggplot_build(empty)$layout$layout), 4L)
  expect_true(all(is.finite(empty$data$Y)))
  expect_true(any(grepl("0 of 48 persons", attr(empty, "mfrm_notes"))))
  expect_no_warning(ggplot2::ggplotGrob(empty))
})

test_that("Wright histograms count finite scores and densities use a separate scale", {
  f <- presentation_fit("core-jml.rds")
  f$person$Estimate <- rep(NA_real_, nrow(f$person))
  f$person$Estimate[1:6] <- c(-1, -0.75, 0, 0.1, 0.2, 1)
  p <- plot(f, "wright", binwidth = 0.5, person_fill = "constant")
  bins <- presentation_layer(p, "GeomRect")
  expect_equal(bins$Count, c(2, 1, 2, 1))
  expect_equal(bins$Upper - bins$Lower, rep(0.5, 4))
  expect_match(p$labels$x, "N = 6; bin width 0.5")
  expect_match(paste(attr(p, "mfrm_notes"), collapse = " "), "6 of 48")
  den <- plot(f, "wright", person_display = "density")
  expect_match(den$labels$x, "bandwidth")
  density <- presentation_layer(den, "GeomPolygon")$Density
  expect_equal(density[-c(1, length(density))],
               stats::density(f$person$Estimate[1:6])$y)
  f$person$Estimate[1:6] <- 1
  expect_equal(sum(presentation_layer(plot(f, "wright", person_fill = "constant"), "GeomRect")$Count), 6)
  expect_equal(nrow(presentation_layer(plot(f, "wright"), "GeomRect")), 6)
  notes <- paste(attr(plot(f, "wright", person_display = "density"), "mfrm_notes"), collapse = " ")
  expect_match(notes, "common estimate")
  f$person$Estimate[] <- NA_real_
  axis_label <- plot(f, "wright")$labels$x
  expect_match(axis_label, "N = 0")
  expect_error(plot(f, "wright", binwidth = 0), "positive")
})

test_that("Wright counts and densities extend left from their zero", {
  skip_on_cran()
  f <- presentation_fit("core-jml.rds")
  p <- plot(f, "wright", binwidth = .5, person_fill = "constant")
  bars <- presentation_layer(p, "GeomRect")
  axis <- p$scales$get_scales("x")
  zero <- axis$breaks[axis$labels == "0"]
  expect_equal(bars$Left, zero - bars$Count * (zero - min(bars$Left)) / max(bars$Count))
  expect_equal(unique(ggplot2::ggplot_build(p)$data[[2L]]$xmax), zero)
  den <- presentation_layer(plot(f, "wright", person_display = "density"), "GeomPolygon")
  expect_equal(den$XPos[den$Density == 0], rep(zero, sum(den$Density == 0)))
  expect_equal(den$XPos[which.max(den$Density)], min(den$XPos))
})

test_that("star tallies and signed columns agree with hand-counted ruler rows", {
  f <- presentation_fit("core-jml.rds")
  # The two half-row ties (-.25 and .25) join the higher row on this ruler.
  scores <- c(-1, -.5, -.25, rep(0, 7), .25, .5, 1, NA, Inf)
  f$person$Estimate <- rep(NA_real_, nrow(f$person))
  f$person$Estimate[seq_along(scores)] <- scores
  p <- plot(f, "wright", person_display = "stars", yardstick = list(lines = 2, range = c(-.5,.5)))
  marks <- presentation_layer(p, "GeomText")
  expect_equal(marks$Center, c(-1, -.5, 0, .5, 1))
  expect_equal(marks$Count, c(1,1,8,2,1))
  clean <- function(v) trimws(gsub("\u00a0", " ", v, fixed = TRUE))
  expect_equal(clean(marks$Mark), c("+1","+1","** +2","+2","+1"))
  expect_match(p$labels$x, "N = 13; * = 3 persons", fixed = TRUE)
  expect_true(any(grepl("2 finite person estimates outside", attr(p, "mfrm_notes"))))
  expect_equal(p$coordinates$limits$y, c(-.5,.5))
  expect_true(all(c("+Person", "-Rater", "-Criterion") %in% p$scales$get_scales("x")$labels))
  expect_equal(presentation_layer(plot(f, "wright", yardstick = 2, person_fill = "constant"), "GeomRect")$Count, marks$Count)
  d <- plot(f, "wright", person_display = "stars", persons_per_star = 2, yardstick = 2)
  expect_equal(clean(presentation_layer(d, "GeomText")$Mark[3]), "****")
  f$person$Estimate[] <- 0
  large <- plot(f, "wright", person_display = "stars", yardstick = 2)
  expect_equal(clean(presentation_layer(large, "GeomText")$Mark), "16 x *")
  f$person$Estimate[] <- NA_real_
  empty <- plot(f, "wright", person_display = "stars", yardstick = 2)
  expect_match(empty$labels$x, "N = 0")
  expect_false(any(vapply(empty$layers, function(l) "Mark" %in% names(l$data), logical(1))))
  expect_error(plot(f, "wright", person_display = "stars", persons_per_star = 1.5), "positive whole")
  expect_error(plot(f, "wright", yardstick = list(lines = 0)), "positive")
  expect_error(plot(f, "wright", yardstick = list(lines = 2, range = c(1,-1))), "increasing")
  expect_error(plot(f, "wright", binwidth = .5, yardstick = 2), "binwidth")
})

test_that("conditional Wright crossings give equal adjacent response probabilities", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  context <- data.frame(Rater = factor("R04"), Criterion = factor("Content"))
  ability_only <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    model = "GPCM", step_facet = "Criterion", slope_facet = c("Rater", "Criterion"),
    spec = list(slope_reference = "Rater", slope_type = "ability_only",
                gpcm_mml_identification = "fixed_standard_normal"))
  for (f in list(presentation_fit("core-jml.rds"), presentation_fit("measurement-fits.rds"), ability_only)) {
    p <- plot(f, "wright", newdata = context, fair_average = TRUE)
    points <- presentation_layer(p, "GeomPoint")
    crossing <- points$Logit[points$Panel == "Ability crossings"]
    expect_length(crossing, 3L)
    # Independent category probabilities for the observed reference slope and shared design.
    ticks <- attr(p, "mfrm_fair_average")
    base <- sum(vapply(split(f$facets, f$facets$Facet), function(tb) tb$Sign[1] * mean(tb$Estimate), numeric(1)))
    alpha <- if (length(f$alpha_obs)) exp(mean(log(f$alpha_obs))) else 1
    fair_value <- function(th) {
      k <- seq.int(0, f$rating_max - f$rating_min)
      score_by_group <- apply(f$step_cumulative, 1L, function(cum) {
        lp <- if (f$encoding$slope_formula == 1L) k * (alpha * th + base) - cum else
          alpha * (k * (th + base) - cum)
        prob <- exp(lp - max(lp))
        sum((f$rating_min + k) * prob) / sum(prob)
      })
      mean(score_by_group[f$encoding$step_group0 + 1L])
    }
    expect_true(nrow(ticks) >= 2L)
    expect_equal(vapply(ticks$Logit, fair_value, numeric(1)), ticks$FairAverage, tolerance = 1e-8)
    expect_equal(vapply(f$person$Estimate, fair_value, numeric(1)), f$person$FairM, tolerance = 1e-8)
    prob <- predict(f, context[rep(1L, 3L), ], theta = crossing, type = "probs")
    expect_equal(prob[cbind(1:3, 1:3)], prob[cbind(1:3, 2:4)], tolerance = 1e-10)
    expect_match(attr(p, "mfrm_notes")[1], "Rater = R04, Criterion = Content", fixed = TRUE)
    curves <- plot(f, "category_curves", newdata = context)$data
    at_zero <- subset(curves, theta == 0)
    expect_equal(at_zero$Probability, as.numeric(predict(f, context, theta = 0, type = "probs")))
  }
  expect_error(plot(ability_only, "wright", newdata = d[1:2, ]), "one row")
})

test_that("Wright histogram tiles retain counts, bin boundaries and individual Fair averages", {
  fit <- presentation_fit("core-jml.rds")
  base <- plot(fit, "wright", binwidth = .5, person_fill = "constant")
  bins <- presentation_layer(base, "GeomRect")
  p <- plot(fit, "wright", binwidth = .5)
  tiles <- presentation_layer(p, "GeomRect")
  points <- function(g) {
    i <- which(vapply(g$layers, function(layer) inherits(layer$geom, "GeomPoint"), logical(1)))
    ggplot2::ggplot_build(g)$data[[i]]
  }
  markers <- points(p)
  expect_identical(unique(points(base)$colour), "#303030")
  expect_equal(length(unique(markers$shape)), 3L)
  expect_identical(unique(markers$colour), "#303030")
  expect_gt(length(unique(ggplot2::ggplot_build(p)$data[[2]]$fill)), 1L)
  expect_null(attr(p, "mfrm_fair_average"))
  expect_false(any(grepl("Fair average", p$scales$get_scales("x")$labels)))
  both <- plot(fit, "wright", binwidth = .5, person_fill = "fair_average", fair_average = TRUE)
  expect_identical(attr(both, "mfrm_fair_average"), attr(base, "mfrm_fair_average"))
  expect_identical(presentation_layer(both, "GeomRect"), tiles)
  expect_identical(tiles$Lower, rep(bins$Lower, bins$Count))
  expect_identical(tiles$Upper, rep(bins$Upper, bins$Count))
  expect_equal(sort(tiles$FairAverage), sort(fit$person$FairM))
  expect_equal(tiles$Right - tiles$Left, rep(.94 / max(bins$Count), nrow(tiles)))
  expect_false("Person" %in% names(tiles))
  expect_equal(p$scales$get_scales("fill")$limits, c(fit$rating_min, fit$rating_max))
  expect_null(base$scales$get_scales("fill"))
  expect_null(attr(plot(fit, "wright", person_fill = "fair_average",
                        fair_average = FALSE), "mfrm_fair_average"))
  for (mode in c("stars","density"))
    expect_error(plot(fit, "wright", person_fill = "fair_average", person_display = mode), "histogram")
  expect_error(plot(fit, "wright", person_fill = "pass"), "constant")
  # Ties at -0.25 and 0.25 go up to the next half-logit row. Keep empty
  # rows empty and exclude a non-finite ability, even if it has a stored score.
  fit$person$Estimate[] <- NA_real_
  fit$person$Estimate[1:5] <- c(.25, -.25, -1.5, .25, .15)
  fit$person$FairM[1:5] <- c(3.4, 2.3, 1.8, 2.9, NA)
  p <- plot(fit, "wright", yardstick = 2, person_fill = "fair_average", palette = "monochrome")
  tiles <- presentation_layer(p, "GeomRect")
  expect_equal(tiles$Lower, c(-1.75, -.25, -.25, .25, .25))
  expect_equal(tiles$FairAverage, c(1.8, 2.3, NA, 2.9, 3.4))
  expect_true(any(grepl("unavailable Fair averages", attr(p, "mfrm_notes"))))
  expect_equal(ggplot2::ggplot_build(p)$data[[2]]$fill[3], "black")
  fit$converged <- FALSE
  expect_warning(held <- plot(fit, "wright", person_fill = "fair_average"), "colours withheld")
  expect_false("FairAverage" %in% names(presentation_layer(held, "GeomRect")))
  expect_null(held$scales$get_scales("fill"))
})

test_that("Wright maps spread crowded panels without sampling or changing vertical positions", {
  f <- presentation_fit("core-jml.rds")
  r <- which(f$facets$Facet == "Rater")[1L]
  raters <- f$facets[rep(r, 500), ]
  raters$Level <- sprintf("R%03d", 1:500)
  raters$Estimate <- rep(seq(-1,1,length.out=25), each=20)
  f$facets <- rbind(raters, f$facets[f$facets$Facet != "Rater", ])
  # Supply the location status too. The original four-rater assignment
  # cannot define reportability for these 500 synthetic layout points.
  f$facets$ElementStatus <- "ready"
  p <- plot(f, "wright", fair_average = FALSE)
  markers <- presentation_layer(p, "GeomPoint")
  d <- markers[markers$Panel == "Rater", ]
  expect_identical(d$Logit, raters$Estimate)
  expect_equal(anyDuplicated(d[c("XPos", "Logit")]), 0L)
  expect_true(all(abs(d$XPos-2) < .5))
  expect_true("Rater (n = 500)" %in% p$scales$get_scales("x")$labels)
  expect_false(any(presentation_layer(p, "GeomText")$Panel == "Rater"))
  expect_error(plot(f, "wright", compact = 1), "compact")
})

test_that("Wright dots preserve tied logits and shade only the shared score ruler", {
  f <- presentation_fit("core-jml.rds")
  f$person$Estimate[1:4] <- c(.121, .121, .122, NA_real_)
  dots <- function(...) plot(f, "wright", person_display = "dots", person_fill = "fair_average", ...)
  p <- dots()
  d <- presentation_layer(p, "GeomPoint")
  expect_equal(d$Logit, sort(f$person$Estimate))
  expect_equal(anyDuplicated(d), 0L)
  expect_false("Person" %in% names(d))
  expect_equal(d$ModelSE, f$person$ModelSE[order(f$person$Estimate, na.last = NA)])
  small <- dots(compact = TRUE)
  expect_identical(presentation_layer(small, "GeomPoint"), d)
  expect_identical(attr(small, "mfrm_fair_bands"), attr(p, "mfrm_fair_bands"))
  expect_true(all(nchar(strsplit(small$labels$caption, "\n")[[1]])<=40))
  b <- attr(p, "mfrm_fair_bands")
  expect_null(attr(p, "mfrm_fair_average"))
  expect_identical(attr(dots(fair_average = TRUE), "mfrm_fair_bands"), b)
  expect_equal(floor(d$ScaleAverage + .5), b$Score[findInterval(d$Logit, b$Bottom)])
  expect_match(p$scales$get_scales("x")$labels[1], "47 of 48 shown")
  cap <- strsplit(dots(show_notes = TRUE)$labels$caption, "\n")[[1]]
  expect_equal(sum(grepl("Bands show", cap)), 1L)
  expect_equal(head(b$Top,-1), tail(b$Bottom,-1))
  expect_true(nrow(b) > 1)
  ticks <- attr(dots(fair_average = TRUE), "mfrm_fair_average")
  expect_gt(nrow(ticks), 0)
  for (i in seq_len(nrow(b)-1L)) {
    at <- match(b$Score[i]+.5, ticks$FairAverage)
    if (!is.na(at)) expect_equal(b$Top[i], ticks$Logit[at], tolerance = 1e-8)
  }
  zoom <- dots(yardstick = list(lines = 3, range = c(-.5,.5)), fair_average = FALSE)
  expect_equal(presentation_layer(zoom, "GeomPoint")$Logit, d$Logit[abs(d$Logit)<=.5])
  axes <- Filter(function(l) inherits(l$geom, "GeomSegment") && "x" %in% names(l$data), zoom$layers)
  line <- Filter(function(l) all(l$data$x == l$data$xend & l$data$y != l$data$yend), axes)[[1]]$data
  expect_gt(line$x, max(d$XPos))
  expect_match(zoom$scales$get_scales("x")$labels[1], sprintf("%d of 48 shown", sum(abs(d$Logit)<=.5)))
  expect_false(any(grepl("all bins", attr(zoom,"mfrm_notes"))))
  expect_null(attr(zoom, "mfrm_fair_average"))
  expect_equal(range(attr(zoom, "mfrm_fair_bands")[c("Bottom","Top")]), c(-.5,.5))
  expect_null(attr(plot(f,"wright",person_display="dots",person_fill="constant"), "mfrm_fair_bands"))
  expect_false(is.null(attr(plot(f,"wright",person_display="dots"), "mfrm_fair_bands")))
  expect_error(dots(binwidth = .25), "Omit binwidth")
  f$converged <- FALSE
  expect_warning(held <- dots(), "colours withheld")
  expect_null(attr(held,"mfrm_fair_bands"))
  expect_null(presentation_layer(held, "GeomPoint")$ModelSE)
  expect_null(attr(held,"mfrm_fair_average"))
  expect_match(held$labels$caption, "withheld")
})

test_that("Wright Fair average separates a pooled rubric mix from a specified reference panel", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  # Half of the examinees have no Content ratings.
  d <- d[!(as.integer(sub("P", "", d$Person)) %% 2L == 0L & d$Criterion == "Content"), ]
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "PCM", step_facet = "Criterion")
  plan <- data.frame(Rater = c("R02", "R04"), Criterion = c("Accuracy", "Content"), Weight = c(1, 3))
  p <- plot(fit, "wright", yardstick = list(lines = 2, range = c(-2,2)), fair_average = TRUE)
  actual <- attr(p, "mfrm_fair_average")
  counts <- table(factor(d$Criterion, levels = fit$encoding$step_owners))
  expect_equal(unname(attr(actual, "step_weights")), as.numeric(counts / sum(counts)))
  expect_equal(unique(actual$Reference), "Rating-weighted step-group mix")
  pooled <- plot(fit, "wright", person_display = "dots", person_fill = "fair_average")
  expect_match(pooled$labels$caption, "Individual Fair averages can differ")
  offset <- sum(vapply(split(fit$facets, fit$facets$Facet), function(tb) tb$Sign[1] * mean(tb$Estimate), numeric(1)))
  eval_group <- function(th) apply(fit$step_cumulative, 1L, function(cum) {
    k <- seq_along(cum) - 1L
    lp <- (th + offset) * k - cum
    w <- exp(lp - max(lp))
    sum((fit$rating_min + k) * w)/sum(w)
  })
  expect_equal(vapply(actual$Logit, function(th) weighted.mean(eval_group(th), as.numeric(counts)), numeric(1)),
               actual$FairAverage, tolerance = 1e-8)
  wf <- mfrm_workflow(d, "Person", c("Rater","Criterion"), "Score", fit = fit)
  specified <- plot(wf, "wright", draw = FALSE, newdata = plan[1, ], reference_plan = plan,
                    yardstick = list(lines = 2, range = c(-2,2)), fair_average = TRUE)
  ticks <- attr(specified, "mfrm_fair_average")
  expect_equal(attr(ticks, "reference_plan")$NormalizedWeight, c(.25,.75))
  direct <- function(th) weighted.mean(predict(fit, plan[c("Rater","Criterion")], theta = th), plan$Weight)
  expect_equal(vapply(ticks$Logit, direct, numeric(1)), ticks$FairAverage, tolerance = 1e-8)
  p_dots <- plot(wf, "wright", draw = FALSE, person_display = "dots", person_fill = "fair_average",
                 reference_plan = plan, yardstick = list(lines = 2, range = c(-3,3)))
  bands <- attr(p_dots, "mfrm_fair_bands")
  dots <- presentation_layer(p_dots, "GeomPoint")
  expect_equal(dots$ScaleAverage, vapply(dots$Logit, direct, numeric(1)), tolerance = 1e-9)
  expect_identical(unique(dots$Reference), "reference plan")
  idx <- which(abs(fit$person$Estimate) <= 3)
  expect_equal(dots$PosteriorSD, fit$person$PosteriorSD[idx[order(fit$person$Estimate[idx])]])
  expect_gt(nrow(bands), 1)
  expect_equal(vapply(head(bands$Top, -1), direct, numeric(1)), head(bands$Score,-1) + .5,
               tolerance = 1e-8)
  expect_equal(vapply(fit$person$Estimate, direct, numeric(1)),
               fair_average_table(fit, reference_plan = plan)$reference_scores$Estimate, tolerance = 1e-10)
  expect_false(isTRUE(all.equal(actual$Logit, ticks$Logit)))
  colour <- function(...) presentation_layer(plot(wf, "wright", draw = FALSE,
    person_fill = "fair_average", yardstick = 2, ...), "GeomRect")
  individual <- colour()
  common <- colour(reference_plan = plan)
  check_bins <- function(tiles, fair) {
    lower <- floor(fit$person$Estimate * 2 + .5) / 2 - .25
    expect_equal(tiles$Lower, sort(lower))
    expect_equal(tiles$FairAverage, fair[order(lower, fair)], tolerance = 1e-9)
  }
  check_bins(individual, fit$person$FairM)
  check_bins(common, fair_average_table(fit, reference_plan = plan)$reference_scores$Estimate)
  expect_false(isTRUE(all.equal(individual$FairAverage, common$FairAverage)))
  expect_identical(individual$Left, common$Left)
  expect_null(attr(plot(fit, "wright", fair_average = FALSE), "mfrm_fair_average"))
  expect_error(plot(fit, "wright", reference_plan = transform(plan, Weight = -1)), "positive")
  fit$converged <- FALSE
  withheld <- plot(fit, "wright", reference_plan = plan, fair_average = TRUE)
  expect_null(attr(withheld, "mfrm_fair_average"))
  expect_true(any(grepl("Fair average withheld:.*optimizer_not_converged", attr(withheld, "mfrm_notes"))))
})

test_that("formatted parameters preserve the interval basis, units and summary access", {
  skip_on_cran()
  f <- presentation_fit("measurement-fits.rds")
  for (basis in c("model", "real", "sandwich")) {
    tab <- .mfrm_parameter_table(f, "facets", basis, 0.9)
    expect_equal(tab$Estimate, f$facets$Estimate)
    expect_equal(tab$SE, f$facets[[switch(basis, model="ModelSE", real="RealSE", sandwich="SandwichSE")]])
    expect_equal(unname(as.matrix(tab[c("Lower", "Upper")])),
                 unname(confint(f, component = "facets", se_type = basis, level = 0.9)))
  }
  slopes <- .mfrm_parameter_table(f, "slopes", "sandwich", .95)
  expect_equal(slopes$Lower, slopes$Estimate * exp(-qnorm(.975) * slopes$SE / slopes$Estimate))
  expect_match(format_mfrm_table(f, "persons"), "Posterior SD")
  expect_match(format_mfrm_table(f, "raters", se_type = "real", level = .9), "Real SE .*90% lower")
  expect_error(format_mfrm_table(f, "steps", se_type = "real"), "Real SE")
  expect_output(print(summary(f)), "Inference: ready")
  expect_equal(summary(f)$facets$Estimate, f$facets$Estimate)
  expect_equal(summary(f)$facets$ModelSE, f$facets$ModelSE)
  if ("PostInfitMnSq" %in% names(f$facets) && any(is.finite(f$facets$PostInfitMnSq))) {
    expect_equal(summary(f)$facets$InfitMnSq, f$facets$PostInfitMnSq)
    expect_equal(summary(f)$facets$OutfitMnSq, f$facets$PostOutfitMnSq)
  } else {
    expect_equal(summary(f)$facets, f$facets)
  }
  expect_equal(summary(f)$overview$Persons, f$n_person)
  if (requireNamespace("kableExtra", quietly=TRUE)) {
    h <- format_mfrm_table(f, "raters", engine = "kableExtra")
    expect_match(as.character(h), "GPCM \\(MML\\)")
  }
  if (requireNamespace("flextable", quietly=TRUE))
    expect_equal(format_mfrm_table(f, "raters", engine = "flextable")$body$dataset$Estimate,
                 round(f$facets$Estimate[f$facets$Facet == "Rater"], 3))
})

test_that("model tables align shared parameter meanings and delegate comparisons", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  rsm <- make_core_mml()
  pcm <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "PCM", step_facet = "Criterion")
  models <- list(RSM = rsm, PCM = pcm)
  tab <- .mfrm_models_table(models, "steps", "model", .95, 3, FALSE)
  expect_true(all(tab[[6]][tab$Group == "Shared steps"] == "Not in model"))
  expect_true(all(tab[[5]][tab$Group == "Steps within Criterion"] == "Not in model"))
  expect_equal(nrow(tab), nrow(rsm$steps) + nrow(pcm$steps))
  ref <- compare_mfrm(rsm, pcm, labels = names(models), nested = TRUE)
  out <- .mfrm_models_table(models, "comparison", "model", .95, 3, TRUE)
  expect_equal(as.numeric(out[["Model PCM"]][out$Statistic == "AIC"]), round(ref$table$AIC[2], 3))
  expect_match(out[["Model PCM"]][out$Statistic == "LRT"], as.character(round(ref$lrt$ChiSq, 3)), fixed = TRUE)
  expect_match(format_mfrm_table(list(JML = presentation_fit("core-jml.rds"), MML = rsm)),
               "Differences unavailable")
  expect_error(format_mfrm_table(list(rsm, pcm)), "unique nonempty")
  changed <- pcm
  changed$encoding$weight[1] <- 2
  expect_error(format_mfrm_table(list(RSM=rsm, PCM=changed), "facets"), "matching observations")
  expect_match(format_mfrm_table(list(RSM=rsm, PCM=pcm), "slopes"), "No rows")
  gm <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "GPCM",
    slope_facet = "Rater", step_facet = "Criterion")
  sl <- .mfrm_models_table(list(RSM=rsm, PCM=pcm, GMFRM=gm), "slopes", "model", .95, 3, FALSE)
  expect_equal(sl$Level, gm$slopes$Level)
  expect_true(all(sl[[5]] == "Not in model" & sl[[6]] == "Not in model"))
  expect_false(any(sl[[7]] == "Not in model"))
})

test_that("optional widgets retain counts, diagnostic notes, and conditional curves", {
  skip_if_not_installed("plotly")
  f <- presentation_fit("core-jml.rds")
  wf <- mfrm_workflow(load_mfrmr_data("example_core"), "Person", c("Rater","Criterion"), "Score", fit = f)
  ctx <- data.frame(Rater = c("R01","R04"), Criterion = "Content")
  w <- plot(f, "wright", interactive = TRUE)
  text <- function(w) unlist(lapply(plotly::plotly_build(w)$x$data, "[[", "text"), use.names = FALSE)
  expect_s3_class(w, "plotly")
  rendered <- w$preRenderHook(w)
  expect_identical(rendered$x$data, plotly::plotly_build(w)$x$data)
  expect_null(rendered$x[["attrs"]])
  dir <- withr::local_tempdir()
  expect_no_warning(htmlwidgets::saveWidget(w, file.path(dir, "map.html"),
                                            selfcontained = FALSE))
  expect_true(file.exists(file.path(dir, "map.html")))
  tiles <- plot(wf, "wright", interactive = TRUE, person_fill = "fair_average")
  hover <- text(tiles)
  expect_true(any(grepl("Bin Count: .*Fair average: ", hover)))
  expect_false(any(grepl("Person: P", hover)))
  dots <- plot(wf, "wright", interactive = TRUE, person_fill = "fair_average", person_display = "dots")
  expect_true(nrow(attr(dots,"mfrm_fair_bands")) > 1)
  expect_match(dots$x$layout$xaxis$title$text, "nearest score")
  expect_null(attr(dots,"mfrm_fair_average"))
  expect_true(any(grepl("Fair average on shared scale", text(dots))))
  expect_true(any(grepl("Model SE (logits)", text(dots), fixed = TRUE)))
  expect_false(any(grepl("Person: P", text(dots))))
  expect_equal(sum(startsWith(text(dots), "Logit: "), na.rm = TRUE), sum(is.finite(f$person$Estimate)))
  expect_equal(attr(w, "mfrm_notes"), attr(plot(f, "wright"), "mfrm_notes"))
  objects <- if (mfrmr_full_regression()) list(f, wf) else list(f)
  for (obj in objects) {
    plain <- if (inherits(obj, "mfrm_fit")) w else plot(obj, "wright", interactive = TRUE)
    expect_null(plain$append)
    expect_null(plain$x$layout$title)
    noted <- plot(obj, "wright", interactive = TRUE, show_notes = TRUE)
    expect_length(noted$append, 1L)
    expect_identical(attr(noted, "mfrm_notes"), attr(plain, "mfrm_notes"))
    expect_match(as.character(noted$append[[1L]]), "<li>", fixed = TRUE)
  }
  expect_true(any(grepl("Count: [0-9]", text(w))))
  if (mfrmr_full_regression()) {
    stars <- plot(wf, "wright", person_display = "stars", persons_per_star = 3,
                  yardstick = list(lines = 2, range = c(-2,2)), interactive = TRUE)
    traces <- Filter(function(tr) identical(tr$textposition, "middle left"), plotly::plotly_build(stars)$x$data)
    expect_length(traces, 1L)
    static <- plot(f, "wright", person_display = "stars", yardstick = list(lines = 2, range = c(-2,2)))
    marks <- presentation_layer(static, "GeomText")
    expect_equal(as.character(traces[[1L]]$text), marks$Mark)
    expect_equal(as.integer(sub(".*Count: ", "", traces[[1L]]$hovertext)), marks$Count)
    expect_equal(stars$x$layout$yaxis$range, c(-2,2))
    ticks <- attr(static, "mfrm_fair_average")
    expect_equal(attr(stars, "mfrm_fair_average"), ticks)
    fair_trace <- Filter(function(tr) any(grepl("^Fair average: ", tr$hovertext)), stars$x$data)
    expect_length(fair_trace, 1L)
    expect_equal(as.numeric(fair_trace[[1L]]$y), ticks$Logit)
    expect_equal(as.numeric(fair_trace[[1L]]$text), ticks$FairAverage)
  }
  wf_curves <- plot(wf, "category_curves", newdata = ctx, interactive = TRUE)
  expect_true(any(grepl("R04", text(wf_curves))))
  expect_true(any(grepl("Probability: ", text(wf_curves))))
  path <- plot(f, "pathway", interactive = TRUE)
  expect_true(any(grepl("Fit Basis: ", text(path))))
  expect_true(any(vapply(path$x$data, function(tr) identical(tr$textposition, "middle right"), logical(1))))
  expect_error(plot(f, "residual_qq", interactive = TRUE), "Interactive plots support")
})

test_that("plot edits and custom sizes leave subsequent default themes unchanged", {
  f <- presentation_fit("core-jml.rds")
  first <- plot(f, "wright")
  edited <- first + ggplot2::theme(legend.position = "top")
  large <- plot(f, "wright", base_size = 17)
  again <- plot(f, "wright")
  expect_identical(edited$theme$legend.position, "top")
  expect_identical(again$theme$legend.position, "bottom")
  expect_equal(large$theme$text$size, 17)
  expect_equal(again$theme$text$size, 11)
  expect_identical(first$theme, again$theme)
})
