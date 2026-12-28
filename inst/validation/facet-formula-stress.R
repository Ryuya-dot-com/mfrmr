# Rscript inst/validation/facet-formula-stress.R <installed-library> <output-directory>
# Same observed ratings for each pair of fits. Thinning perturbs assignment;
# it does not sample new outcomes or estimate coverage or false-positive rates.
args <- commandArgs(TRUE)
stopifnot(length(args) == 2L)
.libPaths(c(normalizePath(args[1L], mustWork = TRUE), .libPaths()))
library(mfrmr)
script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
description <- file.path(dirname(normalizePath(script)), "..", "..", "DESCRIPTION")
stopifnot(as.character(packageVersion("mfrmr")) == read.dcf(description)[1L, "Version"],
          identical(dirname(find.package("mfrmr")), .libPaths()[1L]))
out <- args[2L]
dir.create(out, recursive = TRUE, showWarnings = FALSE)
d <- load_mfrmr_data("example_bias")
names(d)[names(d) == "Criterion"] <- "Task"
primary <- c("Rater", "Task", "Group")
pair <- list(c("Rater", "Group"))
default_formula <- ~ Rater + Task + Rater:Group
results <- list()

attempt <- function(expr) {
  notices <- character()
  value <- tryCatch(withCallingHandlers(expr, warning = function(w) {
    notices <<- c(notices, conditionMessage(w))
    invokeRestart("muffleWarning")
  }), error = function(e) e)
  list(value = value, warnings = unique(notices))
}

# Reconstruct adjacent-category logits from the labelled result tables alone.
# The counts here use a single 1--4 rubric. The grid includes empty cells.
check_probabilities <- function(fit, cols, pairs, positive) {
  retained <- fit$encoding$retained_data
  grid <- expand.grid(lapply(retained[cols], unique), stringsAsFactors = FALSE)
  grid$theta <- rep_len(c(-1, 0, .7), nrow(grid))
  actual <- predict(fit, grid, type = "probs")
  expected <- t(vapply(seq_len(nrow(grid)), function(i) {
    location <- 0
    for (nm in cols) {
      b <- fit$facets[fit$facets$Facet == nm & fit$facets$Level == grid[[nm]][i], ]
      stopifnot(nrow(b) == 1L)
      location <- location + (if (nm %in% positive) 1 else -1) * b$Estimate
    }
    for (p in pairs) {
      b <- fit$interactions
      hit <- b$FacetA == p[1] & b$FacetB == p[2] &
        b$LevelA == grid[[p[1]]][i] & b$LevelB == grid[[p[2]]][i]
      stopifnot(sum(hit) == 1L)
      location <- location + (if (p[1] %in% positive) 1 else -1) * b$Estimate[hit]
    }
    alpha <- 1
    for (nm in unique(fit$slopes$Facet)) {
      b <- fit$slopes
      alpha <- alpha * b$Estimate[b$Facet == nm & b$Level == grid[[nm]][i]]
    }
    steps <- fit$steps
    owner <- unique(steps$StepFacet)
    if (!identical(owner, "Common")) steps <- steps[steps$ScaleLevel == grid[[owner]][i], ]
    thresholds <- steps$Estimate[order(steps$StepIndex)]
    lp <- c(0, cumsum(alpha * (grid$theta[i] + location - thresholds)))
    mass <- exp(lp - max(lp))
    mass / sum(mass)
  }, numeric(4L)))
  max(abs(actual - expected))
}

run <- function(label, data, expected = "ready", seed = NA_integer_, options = list(),
                formula = default_formula, cols = primary, pairs = pair, fixed = tail(cols, 1),
                person = "Person", score = "Score", reject = NULL, within_rank = NULL) {
  common <- c(list(data = data, person = person, score = score, rating_min = 1, rating_max = 4), options)
  form <- attempt(do.call(fit_mfrm, c(common, list(formula = formula))))
  old <- attempt(do.call(fit_mfrm, c(common, list(facets = cols, dummy_facets = fixed, facet_interactions = pairs))))
  a <- form$value
  b <- old$value
  status <- function(f) if (inherits(f, "error")) "error" else f$readiness$status
  # Record independence of the rating assignments in addition to counts per cell.
  kept <- !is.na(data[[score]]) & complete.cases(data[cols])
  if (!is.null(options$weight)) kept <- kept & data[[options$weight]] > 0
  if (!is.null(options$missing_codes)) kept <- kept & !data[[score]] %in% options$missing_codes
  x <- data[kept, , drop = FALSE]
  rater <- if ("Rater" %in% cols) "Rater" else "Rater ID"
  counts <- table(factor(x[[rater]], levels = unique(data[[rater]])),
                  factor(x$Group, levels = unique(data$Group)))
  shared <- crossprod(table(x[[person]], x[[rater]]) > 0)
  row <- data.frame(scenario = label, seed = seed, attempted_rows = nrow(data), retained = nrow(x),
                    persons = length(unique(x[[person]])), min_cell = min(counts), empty_cells = sum(counts == 0),
                    raters_in_all_groups = sum(rowSums(counts > 0) == ncol(counts)),
                    min_shared_persons = min(shared[lower.tri(shared)]),
                    target_persons = length(unique(x[[person]][x[[rater]] == "R04" & x$Group == "B"])),
                    within_rank = NA_integer_, formula_status = status(a),
                    explicit_status = status(b), converged = NA, intervals_returned = FALSE,
                    target_se = NA_real_, max_prob_error = NA_real_, reasons = "", warnings = paste(form$warnings, collapse = " | "),
                    passed = FALSE, detail = "")
  check <- attempt({
    if (expected == "error") {
      stopifnot(inherits(a, "error"), inherits(b, "error"),
                grepl(reject, conditionMessage(a)), grepl(reject, conditionMessage(b)))
      row$reasons <- conditionMessage(a)
    } else {
      stopifnot(!inherits(a, "error"), !inherits(b, "error"),
                expected == "assess" || identical(status(a), expected))
      fields <- c("facets", "interactions", "steps", "slopes", "person", "n_free_par", "loglik", "readiness")
      stopifnot(identical(a[fields], b[fields]), identical(a$encoding$retained_rows, which(kept)),
                identical(a$encoding$retained_rows, b$encoding$retained_rows))
      row$converged <- a$converged
      row$reasons <- paste(a$readiness$reason_codes, collapse = " | ")
      tb <- a$interactions
      if (!is.null(within_rank)) {
        # Independent sum contrasts for these 4-rater, 4-task, 2-group designs.
        # Removing person means discards differences supplied only by the population model.
        sum_codes <- function(id) contr.sum(length(unique(id)))[as.integer(factor(id)), , drop = FALSE]
        r <- sum_codes(x$Rater)
        m <- cbind(r, sum_codes(x$Task), r * drop(sum_codes(x$Group)))
        within <- qr.resid(qr(model.matrix(~ 0 + factor(Person), data = x)), m)
        row$within_rank <- sum(svd(within, nu = 0, nv = 0)$d > 1e-9)
        stopifnot(ncol(m) == 9L, row$within_rank == within_rank, isTRUE(a$converged))
        if (within_rank < ncol(m)) {
          stopifnot(identical(a$readiness$reason_codes, "population_assumption_linked"),
                    nrow(tb) == 8L, all(is.finite(tb$Estimate)),
                    all(is.na(tb$ModelSE)), all(is.na(tb$pValue)))
        }
      }
      for (nm in unique(tb$Interaction)) {
        cells <- tb[tb$Interaction == nm, ]
        margins <- xtabs(Estimate ~ LevelA + LevelB, cells)
        stopifnot(max(abs(c(rowSums(margins), colSums(margins)))) < 1e-8)
      }
      row$target_se <- tb$ModelSE[tb$LevelA == "R04" & tb$LevelB == "B"][1L]
      ci <- attempt(confint(a, component = "interactions"))$value
      if (a$readiness$ready) {
        stopifnot(is.matrix(ci), all(is.finite(ci)), identical(ci, confint(b, component = "interactions")))
        ambiguous <- unique(rownames(ci)[duplicated(rownames(ci))])
        for (name in ambiguous) {
          matches <- which(rownames(ci) == name)
          by_name <- attempt(confint(a, component = "interactions", parm = name))$value
          stopifnot(inherits(by_name, "error"), grepl("Ambiguous", conditionMessage(by_name)),
                    identical(confint(a, component = "interactions", parm = matches), ci[matches, , drop = FALSE]))
        }
        row$intervals_returned <- TRUE
        row$max_prob_error <- check_probabilities(a, cols, pairs, options$positive_facets)
        stopifnot(row$max_prob_error < 1e-10)
        wave <- x[x[[person]] == x[[person]][1L], , drop = FALSE]
        stopifnot(identical(predict(a, wave, type = "wle"), predict(b, wave, type = "wle")))
      } else stopifnot(inherits(ci, "error"), grepl("not ready", conditionMessage(ci)))
    }
    TRUE
  })$value
  row$passed <- isTRUE(check)
  if (!row$passed) row$detail <- conditionMessage(check)
  results[[length(results) + 1L]] <<- row
}

run("balanced", d, within_rank = 9L)
target <- which(d$Rater == "R04" & d$Group == "B")
thin <- function(selected) d[!seq_len(nrow(d)) %in% setdiff(target, selected), ]
run("empty_R04_B", thin(integer()), "review_required", within_rank = 8L)
# Matched samples nested within each seed; controls at 0 and 48 run once.
for (seed in 101:124) {
  set.seed(seed)
  ranking <- sample(target)
  for (n in c(1, 4, 12)) run(paste0("R04_B_", n), thin(head(ranking, n)), "assess", seed)
}
home <- with(d, (Rater %in% c("R01", "R02")) == (Group == "A"))
away <- which(!home)
bridge <- unlist(lapply(split(away, d$Rater[away]), head, 1), use.names = FALSE)
run("four_bridge_ratings", d[home | seq_len(nrow(d)) %in% bridge, ], "review_required", within_rank = 8L)
run("one_bridge_rating", d[home | seq_len(nrow(d)) == bridge[1], ], "error", reject = "rank-deficient")
run("exclusive_panels_MML", d[home, ], "error", reject = "rank-deficient")
run("exclusive_panels_PCM_CML", d[home, ], "review_required", options = list(model = "PCM", method = "CML", step_facet = "Task"))
weighted <- transform(d, Weight = as.numeric(Group == "A"))
run("group_lost_zero_weight", weighted, "error", options = list(weight = "Weight"), reject = "Both interaction facets need at least two levels")
missing <- d
missing$Score[missing$Group == "B"] <- 99
run("group_lost_missing_code", missing, "error", options = list(missing_codes = "99"), reject = "Both interaction facets need at least two levels")
incomplete <- d
incomplete$Group[c(2, 6, 8)] <- NA_character_
run("missing_group_ID", incomplete)
rare <- d
top <- which(rare$Score == 4)
rare$Score[top[-1]] <- 3
run("one_top_category", rare)
rare$Score[top] <- 3
run("unobserved_top_category", rare, "review_required")
anch <- data.frame(Facet = "Rater", Level = "R01", Anchor = .3)
run("anchored_positive_rater", d, options = list(positive_facets = "Rater", anchors = anch))
run("reversed_positive_interaction", d, options = list(positive_facets = "Rater"),
    formula = ~ Rater + Task + Group:Rater, pairs = list(c("Group","Rater")))
run("anchor_on_interaction_only_group", d, "error",
    options = list(anchors = data.frame(Facet = "Group", Level = "A", Anchor = .3)), reject = "dummy facet")
run("two_interactions_PCM", d, options = list(model = "PCM", step_facet = "Task"),
    formula = ~ Rater + Task + Rater:Group + Rater:Task, pairs = list(c("Rater","Group"), c("Rater","Task")))
run("thin_GMFRM", thin(target[1:4]), "assess", options = list(model = "GPCM", step_facet = "Task", slope_facet = "Rater"))
run("group_as_main_and_interaction", d, formula = ~ Rater + Task + Group + Rater:Group,
    fixed = NULL, expected = "assess")
run("interaction_only", d, formula = ~ Task + Rater:Group, cols = c("Task","Rater","Group"),
    fixed = c("Rater","Group"))
set.seed(4401)
large <- expand.grid(Person = sprintf("P%03d", 1:96), Task = paste0("T", 1:3), slot = 0:2,
                     stringsAsFactors = FALSE)
idx <- match(large$Person, unique(large$Person)) - 1L
large$Group <- LETTERS[idx %% 4L + 1L]
large$Rater <- sprintf("R%02d", (idx %/% 4L + 5L * large$slot) %% 12L + 1L)
ability <- rnorm(96)
large$Score <- findInterval(ability[idx + 1L] + rlogis(nrow(large)), c(-1, 0, 1)) + 1L
run("twelve_raters_four_groups", large, seed = 4401L)
labels <- d[rev(seq_len(nrow(d))), ]
labels$Rater <- c(R01="Judge", R02="Judge:A", R03="審査員3", R04="審査員4")[labels$Rater]
labels$Group <- c(A="A:B", B="B")[labels$Group]
names(labels)[names(labels) == "Rater"] <- "Rater ID"
run("quoted_name_unicode_colons_reordered", labels, formula = ~ `Rater ID` + Task + `Rater ID`:Group,
    cols = c("Rater ID","Task","Group"), pairs = list(c("Rater ID","Group")))
tab <- do.call(rbind, results)
write.csv(tab, file.path(out, "attempts.csv"), row.names = FALSE, na = "")
writeLines(capture.output(sessionInfo()), file.path(out, "session.txt"))
print(with(tab, table(scenario, formula_status)), zero.print = ".")
if (any(!tab$passed)) { print(tab[!tab$passed, c("scenario", "seed", "detail")]); stop("Stress check failed.") }
