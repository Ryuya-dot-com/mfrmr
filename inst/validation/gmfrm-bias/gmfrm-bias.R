# Source from inst/validation/gmfrm-bias. The returned object has no fit methods.
gmfrm_bias_study <- local({
  sys.source("estimator.R", envir = environment())
  check <- function(valid, message) {
    if (!isTRUE(valid)) stop(message, call. = FALSE)
  }
  function(fit, raters) {
    check(is.list(fit) && identical(fit$method, "JML") &&
            identical(fit$model, "GPCM") && identical(as.character(fit$package_version), "0.4.26") &&
            isTRUE(fit$converged) && isTRUE(fit$readiness$ready),
          "Requires a converged, inference-ready mfrmr 0.4.26 GMFRM JML calibration.")
    e <- fit$encoding
    ctrl <- fit$control
    check(identical(e$slope_type, "full_predictor") &&
            length(e$facets) == 2L && identical(e$base_facets, e$facets) &&
            identical(e$slope_facets, e$facets[1]) &&
            identical(as.integer(lengths(e$facet_levels)), c(3L, 4L)) &&
            all(e$facet_signs == -1) && e$n_step_groups == 1 &&
            e$n_cat == 9 && fit$rating_min == 1 && fit$rating_max == 9 &&
            e$rating_range_source == "declared" && all(fit$steps$Identified) &&
            identical(sort(as.integer(fit$steps$StepIndex)), 1:8),
          "Expected three raters and four tasks in that facet order, full-predictor rater slopes and eight common steps on declared grades 1 to 9.")
    check(ctrl$xtreme == 0 && ctrl$slope_l2_pen == 0 && ctrl$facet_l2_pen == 0 &&
            all(e$weight == 1) && !any(is.finite(e$person_anchor)) &&
            all(unlist(e$anchor_fixed) == 0) && all(unlist(e$slope_fixed) == 0) &&
            !any(as.logical(c(e$facet_dummy, e$facet_noncenter, e$has_custom_facet_map,
                              e$has_custom_step_map, e$custom_step_fixed))) &&
            !length(e$group_anchors) && !length(e$explanatory_meta),
          "Only unanchored, unit-weight calibrations without penalties, recentering exceptions or extreme adjustments are supported.")
    levels <- e$facet_levels[[1]]
    check(is.character(raters) && length(raters) == 2L && !anyDuplicated(raters) &&
            all(raters %in% levels), "Give two different rater labels. The contrast is the second minus the first.")
    map <- c(raters, setdiff(levels, raters))
    mat <- e$facet_mat0
    check(is.matrix(mat) && nrow(mat) == fit$n_obs && ncol(mat) == 2L && all(mat[, 1] %in% 0:2) &&
            all(mat[, 2] %in% 0:3) && length(e$score0) == nrow(mat) && all(e$score0 %in% 0:8) &&
            length(e$person0) == nrow(mat) && length(e$weight) == nrow(mat) &&
            all(e$person0 %in% (seq_len(fit$n_person)-1L)),
          "Missing or inconsistent encoded rating rows.")
    x <- data.frame(Person = e$person0 + 1L,
                    Rater = LETTERS[match(levels[mat[, 1] + 1L], map)],
                    Task = paste0("T", mat[, 2] + 1L), Grade = e$score0 + 1L)
    z <- tryCatch(pack426(x), error = function(err) NULL)
    check(!is.null(z) && z$n == fit$n_person && z$n %in% c(96,192) &&
            all(table(x$Rater, x$Task) == nrow(x)/12) && all(0:8 %in% e$score0),
          "Outside the research design. Check complete paired ratings, global grade support and balanced assignment.")
    freq <- vapply(z$groups, nrow, integer(1))
    wanted <- if (nrow(x) == 4*z$n) 12L else 3L
    check(length(freq) == wanted && all(freq == z$n/wanted) &&
            (wanted == 3L || all(vapply(z$groups, function(g) diff(g[1,4:5]) %in% c(1,3), TRUE))),
          "Each pair of raters must have equal exposure to the tested task combinations.")
    point <- function(j, labs) {
      rows <- fit$facets[fit$facets$Facet == e$facets[j], ]
      rows$Estimate[match(labs, rows$Level)]
    }
    pos <- point(1, map)
    task <- point(2, e$facet_levels[[2]])
    slopes <- fit$slopes$Estimate[match(map, fit$slopes$Level)]
    steps <- fit$steps$Estimate[match(1:8, fit$steps$StepIndex)]
    p <- c(pos[1:2], task[1:3], log(slopes[1:2]), steps[1:7])
    check(all(is.finite(p)) && max(abs(c(sum(pos),sum(task),sum(steps),sum(log(slopes))))) < 1e-6 &&
            max(abs(colMeans(scores(z, p, 0)))) < 1e-5,
          "The unadjusted score or identification constraints do not reproduce the supplied fit.")
    second <- tryCatch(root426(z, -2L), error = identity)
    ans <- if (inherits(second, "error")) root426(z, 3L) else root426(z, 3L, second$p, second$J)
    names12 <- c(paste0(map[2], " - ", map[1]), paste0("Slope ",map), paste0("Step ",1:8))
    tab <- data.frame(Target = names12, JML = unpack(p), Adjusted = ans$estimate,
                      SE = ans$se, Lower = ans$lower, Upper = ans$upper,
                      FamilyLower = ans$simlo, FamilyUpper = ans$simhi, row.names = NULL)
    list(scope = paste("Research only. Separate 95% intervals and Bonferroni bounds for all 12 targets.",
                       "Independent speakers and conditionally independent ratings assumed.",
                       "Do not substitute these values in the original calibration."),
         estimates = tab, direction = fit$direction, extreme = z$extreme, persons = z$n,
         retained = nrow(x), shared = z$n/3, slope_order = map,
         nonincreasing = which(diff(ans$estimate[5:12]) <= 0),
         max_score = ans$maxerr, reciprocal_condition = ans$condition,
         second_start = !inherits(second, "error"))
  }
})
