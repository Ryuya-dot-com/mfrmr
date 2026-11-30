out <- "inst/validation/testlet-rsm/quadrature-pilot"
cache <- "validation-results/testlet-quadrature-pilot"
records <- lapply(list.files(cache, pattern = "[.]rds$", full.names = TRUE), readRDS)
trials <- do.call(rbind, lapply(records, "[[", "trial"))
persons <- do.call(rbind, lapply(records, "[[", "persons"))
key <- c("seed", "blocks", "nodes")
stopifnot(!anyDuplicated(trials[key]), !anyDuplicated(persons[c(key, "person")]),
          all(table(persons$seed, persons$blocks, persons$nodes) %in% c(0L, 40L)))
max_abs <- function(x) if (any(is.finite(x))) max(abs(x[is.finite(x)])) else NA_real_

comparisons <- lapply(split(trials, list(trials$seed, trials$blocks)), function(t) {
  t <- t[order(t$nodes), ]
  stopifnot(identical(t$nodes, if (isTRUE(t$usable[t$nodes == 61L]))
    c(31L, 61L) else c(31L, 61L, 121L)))
  low <- t[1L, ]
  high <- t[nrow(t), ]
  paired <- persons[persons$seed == low$seed & persons$blocks == low$blocks, ]
  a <- paired[paired$nodes == low$nodes, ]
  b <- paired[paired$nodes == high$nodes, ]
  stopifnot(nrow(a) == 40L, identical(a$person, b$person), identical(a$truth, b$truth))
  # Keep a missing reference in the denominator without treating it as accurate.
  comparison <- data.frame(seed = low$seed, blocks = low$blocks, reference_nodes = high$nodes,
                           reference_usable = high$usable, usable31 = low$usable,
                           usable61 = t$usable[t$nodes == 61L],
                           usable121 = if (high$nodes == 121L) high$usable else NA,
                           local_var31 = low$local_variance, person_var31 = low$person_variance,
                           reference_local_var = NA_real_, reference_person_var = NA_real_,
                           reference_contrast_se = NA_real_, local_var_delta = NA_real_,
                           person_var_delta = NA_real_, contrast_se_delta = NA_real_,
                           n_persons_paired = 0L, max_returned_eap_delta = NA_real_,
                           max_returned_sd_delta = NA_real_, max_raw_eap_delta = NA_real_,
                           max_raw_sd_delta = NA_real_, reference_eap_rmse = NA_real_)
  if (!high$usable) return(comparison)
  comparison$reference_local_var <- high$local_variance
  comparison$reference_person_var <- high$person_variance
  comparison$reference_contrast_se <- high$contrast_se
  comparison$local_var_delta <- low$local_variance - high$local_variance
  comparison$person_var_delta <- low$person_variance - high$person_variance
  comparison$contrast_se_delta <- low$contrast_se - high$contrast_se
  comparison$n_persons_paired <- sum(is.finite(a$eap) & is.finite(b$eap))
  comparison$max_returned_eap_delta <- max_abs(a$eap - b$eap)
  comparison$max_returned_sd_delta <- max_abs(a$conditional_sd - b$conditional_sd)
  comparison$max_raw_eap_delta <- max_abs(a$coarse_eap - b$eap)
  comparison$max_raw_sd_delta <- max_abs(a$coarse_sd - b$conditional_sd)
  comparison$reference_eap_rmse <- sqrt(mean((b$eap - b$truth)^2))
  comparison
})
comparisons <- do.call(rbind, comparisons)
stopifnot(nrow(comparisons) == 18L, identical(sort(unique(comparisons$seed)), 6910001:6910006),
          identical(sort(unique(comparisons$blocks)), c(3L, 10L, 30L)))
write.csv(trials, file.path(out, "attempts.csv"), row.names = FALSE)
gz <- gzfile(file.path(out, "person-scores.csv.gz"), "wt")
write.csv(persons, gz, row.names = FALSE)
close(gz)
write.csv(comparisons, file.path(out, "comparisons.csv"), row.names = FALSE)
summary <- do.call(rbind, lapply(split(comparisons, comparisons$blocks), function(d) {
  data.frame(blocks = d$blocks[1L], cohorts = nrow(d), usable31 = sum(d$usable31),
             usable61 = sum(d$usable61), attempted121 = sum(!is.na(d$usable121)),
             usable121 = sum(d$usable121, na.rm = TRUE), references = sum(d$reference_usable),
             max_local_var_delta = max_abs(d$local_var_delta),
             max_person_var_delta = max_abs(d$person_var_delta),
             contrast_se_pairs = sum(is.finite(d$contrast_se_delta)),
             max_contrast_se_delta = max_abs(d$contrast_se_delta),
             returned_eap_pairs = sum(d$n_persons_paired),
             max_returned_eap_delta = max_abs(d$max_returned_eap_delta),
             max_raw_eap_delta = max_abs(d$max_raw_eap_delta),
             max_raw_sd_delta = max_abs(d$max_raw_sd_delta))
}))
write.csv(summary, file.path(out, "summary.csv"), row.names = FALSE)
print(summary, row.names = FALSE, digits = 4)
