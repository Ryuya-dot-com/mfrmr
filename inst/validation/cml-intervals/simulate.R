# Rscript inst/validation/cml-intervals/simulate.R [replicates per condition] [workers] [output directory]
# Run from the repository root with mfrmr and eRm installed.
suppressPackageStartupMessages(library(mfrmr))
stopifnot(requireNamespace("eRm", quietly = TRUE))
args <- commandArgs(TRUE)
B <- if (length(args)) as.integer(args[1L]) else 100L
workers <- if (length(args) >= 2L) as.integer(args[2L]) else 1L
out <- if (length(args) >= 3L) args[3L] else "validation-results/cml-intervals"
stopifnot(B >= 1L, B < 1000000L, workers >= 1L)
dir.create(out, recursive = TRUE, showWarnings = FALSE)

script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
source(file.path(dirname(normalizePath(script)), "rating-design.R"))
targets <- c("R2_minus_R1", "second_step_C1")
z <- qnorm(.975)

# eRm parameterizes the cumulative category easiness. W has one row per
# nonzero category within each rater-criterion cell. Centred steps (-a, a)
# contribute +a at category 1 and zero at category 2.
design <- function(model) {
  cell <- cells[rep(seq_len(nrow(cells)), each = 2L), ]
  k <- rep(1:2, nrow(cells))
  criterion <- match(cell$Criterion, paste0("C", 1:3))
  step_basis <- if (model == "RSM") matrix(1, nrow(cell), 1L) else diag(3)[criterion, ]
  cbind(-k * (as.numeric(cell$Rater == "R2") - .5),
        -k * contr.sum(3)[criterion, ], (k == 1L) * step_basis)
}


fit_mfrmr <- function(d, model) {
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = model,
                  method = "CML", step_facet = if (model == "PCM") "Criterion",
                  rating_min = 0L, rating_max = 2L)
  if (!fit$readiness$ready) stop(paste(fit$readiness$reason_codes, collapse = ","))
  b <- coef(fit, type = "facets")
  V <- vcov(fit, facet = "Rater")[c("R1", "R2"), c("R1", "R2")]
  contrast <- c(-1, 1)
  key <- if (model == "RSM") "Common:Step_2" else "C1:Step_2"
  estimate <- unname(c(b["Rater:R2"] - b["Rater:R1"], coef(fit, "steps")[key]))
  se <- c(sqrt(drop(contrast %*% V %*% contrast)), sqrt(vcov(fit, component = "steps")[key, key]))
  step_ci <- confint(fit, component = "steps")[key, ]
  data.frame(target = targets, estimate, se, lower = c(estimate[1] - z * se[1], step_ci[1]),
             upper = c(estimate[1] + z * se[1], step_ci[2]), loglik = as.numeric(logLik(fit)))
}

fit_erm <- function(d, model) {
  X <- matrix(NA_integer_, n, nrow(cells), dimnames = list(NULL, with(cells, paste(Rater, Criterion))))
  X[cbind(d$Person, match(with(d, paste(Rater, Criterion)), colnames(X)))] <- d$Score
  fit <- eRm::LPCM(X, W = design(model), se = TRUE)
  if (!fit$convergence %in% 1:2) stop(sprintf("nlm convergence code %d", fit$convergence))
  # Coordinates 1 and 4 are respectively the rater contrast and the second
  # centred step (common for RSM, first criterion for PCM).
  idx <- c(1L, 4L)
  estimate <- unname(coef(fit, parm = "eta")[idx])
  se <- unname(sqrt(diag(vcov(fit)))[idx])
  data.frame(target = targets, estimate, se, lower = estimate - z * se,
             upper = estimate + z * se, loglik = logLik(fit)$loglik)
}

grid <- expand.grid(rep = seq_len(B), panel = c("complete", "linked"), model = c("RSM", "PCM"),
                    stringsAsFactors = FALSE)
run_one <- function(i) {
  job <- grid[i, ]
  seed <- 3300000L + as.integer(job$model == "PCM") * 1000000L + job$rep
  d <- simulate_ratings(job$model, job$panel, seed)
  result <- lapply(list(mfrmr = fit_mfrmr, eRm = fit_erm), function(f) {
    tryCatch({
      tab <- f(d, job$model)
      tab$status <- ifelse(is.finite(tab$lower) & is.finite(tab$upper) & tab$se > 0,
                           "available", "invalid_interval")
      tab
    }, error = function(e) data.frame(target = targets, estimate = NA_real_, se = NA_real_,
        lower = NA_real_, upper = NA_real_, loglik = NA_real_, status = conditionMessage(e)))
  })
  if (job$rep == 1L) {
    fixture <- list(seed = seed, version = packageDescription("eRm")$Version, model = job$model,
                    panel = job$panel, data = d, reference = result$eRm)
    saveRDS(fixture, file.path(out, sprintf("erm-cml-%s-%s.rds", job$model, job$panel)), version = 2)
  }
  tab <- do.call(rbind, result)
  tab$engine <- rep(names(result), each = length(targets))
  tab$truth <- rep(c(unname(diff(severity)), step_size[[job$model]][1L]), length(result))
  data.frame(job[rep(1L, nrow(tab)), ], seed, tab, row.names = NULL)
}

parts <- if (workers == 1L) lapply(seq_len(nrow(grid)), run_one) else
  parallel::mclapply(seq_len(nrow(grid)), run_one, mc.cores = workers, mc.set.seed = FALSE)
stopifnot(all(vapply(parts, is.data.frame, logical(1))))
raw <- do.call(rbind, parts)
stopifnot(nrow(raw) == 4L * nrow(grid))
raw_file <- gzfile(file.path(out, "replications.csv.gz"), "wt")
tryCatch(write.csv(raw, raw_file, row.names = FALSE), finally = close(raw_file))
groups <- split(raw, raw[c("model", "panel", "engine", "target")], drop = TRUE)
summary <- do.call(rbind, lapply(groups, function(g) {
  available <- g$status == "available"
  covered <- available & g$lower <= g$truth & g$truth <= g$upper
  rate <- if (any(available)) mean(covered[available]) else NA_real_
  error <- (g$estimate - g$truth)[available]
  data.frame(g[1L, c("model", "panel", "engine", "target")], attempted = nrow(g),
             available = sum(available), covered = sum(covered), coverage = rate,
             mcse = sqrt(rate * (1 - rate) / sum(available)), covered_per_attempt = mean(covered),
             mean_width = mean((g$upper - g$lower)[available]), bias = mean(error),
             rmse = sqrt(mean(error^2)))
}))
write.csv(summary, file.path(out, "coverage.csv"), row.names = FALSE)
paired <- merge(subset(raw, engine == "mfrmr"), subset(raw, engine == "eRm"),
                by = c("model", "panel", "rep", "seed", "target"), suffixes = c(".mfrmr", ".eRm"))
stopifnot(nrow(paired) == nrow(raw) / 2L)
agreement <- do.call(rbind, lapply(split(paired, paired[c("model", "panel", "target")]), function(g) {
  both <- g$status.mfrmr == "available" & g$status.eRm == "available"
  measures <- c("estimate", "se", "lower", "upper", "loglik")
  differences <- vapply(measures, function(m) {
    abs(g[[paste0(m, ".mfrmr")]] - g[[paste0(m, ".eRm")]])
  }, numeric(nrow(g)))
  differences <- matrix(differences, ncol = length(measures), dimnames = list(NULL, measures))
  maxima <- if (any(both)) apply(differences[both, , drop = FALSE], 2L, max) else rep(NA_real_, length(measures))
  data.frame(g[1L, c("model", "panel", "target")], attempted = nrow(g), paired = sum(both),
             within_1e_4 = sum(both & rowSums(differences > 1e-4) == 0L),
             as.list(setNames(maxima, paste0("max_diff_", measures))))
}))
write.csv(agreement, file.path(out, "agreement.csv"), row.names = FALSE)
writeLines(c(trimws(capture.output(sessionInfo()), which = "right"), paste("eRm", packageDescription("eRm")$Version)),
           file.path(out, "session.txt"))
