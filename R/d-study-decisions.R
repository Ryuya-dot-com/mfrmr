# A numeric projection can survive a failed fit, including in an older RDS.
.mfrm_reml_failed <- function(x) identical(x$method_code, "reml") && !isTRUE(x$converged)

.mfrm_withhold_reml <- function(tab) {
  if (!NROW(tab)) return(tab)
  for (key in intersect(names(tab), c("G", "Phi", "PairG"))) {
    tab[[key]][] <- NA_real_
    tab[[paste0(key, "Status")]] <- "REML convergence not established"
    if (key != "PairG" && "GIntervalStatus" %in% names(tab) && "GLower" %in% names(tab)) {
      tab[[paste0(key, "Lower")]] <- tab[[paste0(key, "Upper")]] <- NA_real_
      tab[[paste0(key, "IntervalStatus")]] <- "REML convergence not established"
    }
  }
  tab
}

.mfrm_d_check_interval <- function(method, interval, level) {
  if (!is.character(interval) || length(interval) != 1L ||
      !interval %in% c("none", "mls", "mean_square_region"))
    stop("Choose 'none', 'mls' or 'mean_square_region' for `d_interval`.", call. = FALSE)
  if (interval != "none" && method != "reml")
    stop("Set method = 'reml' for `d_interval`. For balanced ANOVA use confint() on the D-study.", call. = FALSE)
  if (!is.numeric(level) || is.object(level) || length(level) != 1L || !is.null(dim(level)) ||
      !is.finite(level) || level <= 0 || level >= 1)
    stop("`d_level` must be a number strictly between zero and one.", call. = FALSE)
}

# Only the count divisors change. All sampling degrees of freedom belong to the pilot.
.mfrm_d_error <- function(z, counts, key) {
  vapply(z$subsets, function(s) {
    if (identical(s, 1L) || (key == "G" && !1L %in% s)) return(0)
    1 / prod(as.double(counts[s[s > 1L] - 1L]))
  }, 0)
}

.mfrm_d_limits <- function(x, tab, interval, level) {
  if (interval == "none") return(tab)
  columns <- c("IntervalMethod", "IntervalLevel",
    outer(c("G", "Phi"), c("Lower", "Upper", "Decision", "IntervalStatus"), paste0))
  if (any(x$facets %in% columns))
    stop("Rename the facet using a reserved D-study interval column name.", call. = FALSE)
  tab$IntervalMethod <- interval
  tab$IntervalLevel <- level
  z <- if (.mfrm_reml_failed(x)) list(status = "REML convergence not established") else
    .mfrm_reml_strata(x, level, future = TRUE)
  if (isTRUE(z$available) && interval == "mean_square_region")
    setup <- .mfrm_mvgt_ms_region_setup(z$map, level)
  for (key in c("G", "Phi")) {
    status <- rep(z$status %||% "Requires complete balanced crossing and a supported level", nrow(tab))
    lower <- upper <- rep(NA_real_, nrow(tab))
    if (isTRUE(z$available)) for (i in seq_len(nrow(tab))) {
      if (!is.finite(tab[[key]][i])) {
        status[i] <- tab[[paste0(key, "Status")]][i]
        next
      }
      error <- .mfrm_d_error(z, unlist(tab[i, x$facets], use.names = FALSE), key)
      ans <- if (interval == "mls") .mfrm_mvgt_mls_interval(z$ms, z$map, error, level)
             else .mfrm_mvgt_ms_region(z$ms, setup, error)
      status[i] <- ans$status
      if (length(ans$bounds) == 2L && all(is.finite(ans$bounds)) &&
          (interval != "mls" || isTRUE(ans$available))) {
        lower[i] <- ans$bounds[1L]
        upper[i] <- ans$bounds[2L]
      }
    }
    tab[[paste0(key, "Lower")]] <- lower
    tab[[paste0(key, "Upper")]] <- upper
    tab[[paste0(key, "IntervalStatus")]] <- status
  }
  tab
}
