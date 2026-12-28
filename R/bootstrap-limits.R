# For a 2.5% tail, 100 expected observations give a relative Monte
# Carlo SE of sqrt(.975 / 100). This controls rank noise, not coverage.
.mfrm_boot_tail_count <- 100L
.mfrm_boot_minimum <- as.integer(.mfrm_boot_tail_count / .025)
.mfrm_reference_minimum <- as.integer(.mfrm_boot_tail_count / .05)

.mfrm_boot_limits <- function(values, requested, fixed = FALSE) {
  values <- values[is.finite(values)]
  n <- length(values)
  result <- list(n = n, se = if (n >= 2L) stats::sd(values) else NA_real_,
                 lower = NA_real_, upper = NA_real_, status = "too_few_refits")
  if (fixed) {
    result$n <- NA_integer_
    result$se <- NA_real_
    result$status <- "fixed"
  } else if (n != requested) {
    # Dropping failed refits can select on the outcome, including the tails.
    result$status <- "incomplete_refits"
  } else if (n >= .mfrm_boot_minimum) {
    ends <- stats::quantile(values, c(.025, .975), names = FALSE, type = 6L)
    if (all(is.finite(ends)) && ends[1L] < ends[2L]) {
      result$lower <- ends[1L]
      result$upper <- ends[2L]
      result$status <- "exploratory"
    } else result$status <- "unresolved_endpoints"
  }
  result
}

.mfrm_boot_note <- function(status) {
  if (!length(setdiff(status, "fixed"))) return(NULL)
  paste(c(
    if ("legacy_limits" %in% status)
      "Saved percentile limits predate the current refit checks. Repeat the bootstrap.",
    if ("too_few_refits" %in% status)
      sprintf("Percentile limits withheld. Require at least %d usable refits (100 expected in each tail).", .mfrm_boot_minimum),
    if ("incomplete_refits" %in% status)
      "Percentile limits withheld for incomplete refits. Usable draws may exclude a tail.",
    if ("unresolved_endpoints" %in% status)
      "Percentile limits withheld where the two endpoints cannot be distinguished.",
    if ("exploratory" %in% status)
      "Exploratory 2.5% and 97.5% bootstrap percentiles may have less than 95% coverage."
  ), collapse = " ")
}
