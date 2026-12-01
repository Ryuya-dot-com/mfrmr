# Rscript summarize-group.R <original trials> <corrected CML trials> <output directory>
args <- commandArgs(TRUE)
stopifnot(length(args) == 3L, dir.exists(args[3L]))
read_runs <- function(path, methods) {
  if (dir.exists(path)) {
    files <- file.path(path, sprintf("seed-%04d.rds", 1:1000))
    stopifnot(all(file.exists(files)))
    tab <- do.call(rbind, lapply(files, readRDS))
  } else {
    tab <- read.csv(path)
  }
  dims <- c("method", "gap", "effect", "overlap", "seed")
  stopifnot(setequal(tab$method, methods), setequal(tab$gap, c(0, .6)),
            setequal(tab$effect, c(0, .5)), setequal(tab$overlap, c(0L, 2L, 12L)),
            identical(sort(unique(tab$seed)), 8100000L + 1:1000),
            nrow(tab) == length(methods) * 12000L, !anyDuplicated(tab[dims]),
            all(tab$identified == (tab$overlap != 0L | tab$method == "MML_common")),
            all(tab$ratings == rowSums(tab[paste0("cat", 1:4)])),
            all(tab$ratings == c('0'=336L, '2'=344L, '12'=384L)[as.character(tab$overlap)]))
  tab[do.call(order, unname(as.list(tab[dims]))), ]
}

original <- read_runs(args[1L], c("CML", "MML_common", "MML_group"))
fixed <- read_runs(args[2L], "CML")
before <- original[original$method == "CML", ]
same <- c("method", "seed", "gap", "effect", "overlap", "full_ll", "full_converged",
          "ratings", paste0("cat", 1:4))
stopifnot(all(vapply(same, function(nm) identical(before[[nm]], fixed[[nm]]), logical(1))),
          all(!fixed$full_ready[!fixed$identified]),
          all(grepl("conditional_location_rank_deficient", fixed$reason[!fixed$identified])))
both <- fixed$full_ready & before$full_ready
for (nm in c("estimate", "se", "reduced_ll", "lrt_p"))
  stopifnot(identical(fixed[[nm]][both], before[[nm]][both]))

write_gz <- function(dat, name) {
  con <- gzfile(file.path(args[3L], name), "wt")
  on.exit(close(con))
  write.csv(dat, con, row.names = FALSE, na = "")
}
if (dir.exists(args[1L])) write_gz(original, "group-runs.csv.gz")
if (dir.exists(args[2L])) write_gz(fixed, "group-cml-replay.csv.gz")

used <- original
used$original_ready <- used$full_ready
used$original_finite <- is.finite(used$estimate) & is.finite(used$se)
used[used$method == "CML", names(fixed)] <- fixed
groups <- split(used, used[c("method", "overlap", "gap", "effect")], drop = TRUE)
summary_rows <- list()
rate_rows <- list()
z <- qnorm(.975)
mean_or_na <- function(x) if (length(x)) mean(x) else NA_real_
rate <- function(metric, denominator, events, n) {
  ci <- if (n) binom.test(events, n)$conf.int else rep(NA_real_, 2L)
  p <- if (n) events / n else NA_real_
  data.frame(metric, denominator, events, n, proportion = p, mcse = if (n) sqrt(p * (1-p)/n) else NA_real_,
             mc_lower = ci[1L], mc_upper = ci[2L])
}
for (d in groups) {
  key <- d[1, c("method", "overlap", "gap", "effect", "identified")]
  key$source_run <- if (key$method == "CML") "CML_replay" else "original"
  n <- nrow(d)
  ok <- with(d, identified & full_ready & is.finite(se) & se > 0 & is.finite(estimate))
  e <- d$estimate[ok]
  s <- d$se[ok]
  covered <- sum(abs(e - key$effect) <= z*s)
  wald <- sum(abs(e) > z*s)
  lr <- d$lrt_p[is.finite(d$lrt_p) & d$identified]
  stopifnot(n == 1000L, all(d$lrt_df[is.finite(d$lrt_p)] == 3))
  summary_rows[[length(summary_rows)+1L]] <- cbind(key, data.frame(
    attempts = n, converged = sum(d$full_converged), ready = sum(d$full_ready),
    original_ready = sum(d$original_ready), original_finite = sum(d$original_finite),
    original_false_ready = sum(d$original_ready & !d$identified),
    intervals = sum(ok), covered, wald_reject = wald,
    reduced_attempted = sum(d$reduced_attempted), reduced_converged = sum(d$reduced_converged),
    reduced_ready = sum(d$reduced_ready), lrt_available = length(lr), lrt_reject = sum(lr < .05),
    mean_estimate = mean_or_na(e), bias = mean_or_na(e - key$effect), empirical_sd = sd(e),
    mean_se = mean_or_na(s), mean_width = mean_or_na(2*z*s)))
  ratios <- rbind(rate("interval_returned", "attempted", sum(ok), n),
                  rate("lrt_returned", "attempted", length(lr), n))
  for (den in c("available", "attempted")) {
    ni <- if (den == "available") sum(ok) else n
    nl <- if (den == "available") length(lr) else n
    ratios <- rbind(ratios, rate("interval_covers", den, covered, ni),
                    rate("wald_rejects", den, wald, ni),
                    rate("lrt_rejects", den, sum(lr < .05), nl))
  }
  rate_rows[[length(rate_rows)+1L]] <- cbind(key[rep(1L,nrow(ratios)), ], ratios)
}
for (name in c("summary", "rates")) {
  dat <- do.call(rbind, if (name == "summary") summary_rows else rate_rows)
  write.csv(dat, file.path(args[3L], paste0("group-", name, ".csv")), row.names = FALSE, na = "")
}
