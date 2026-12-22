# A paired comparison for example_core. Adapt the roster, target contrast
# and scoring rules together when reusing it with another study design.
run_rating_block <- function(pilot, jobs, plans, methods, threads = 1L) {
  roster <- pilot$encoding$retained_data
  stopifnot(nrow(jobs) > 0L, !anyDuplicated(jobs$Replicate), !anyDuplicated(jobs$Seed),
            length(plans) > 0L, length(names(plans)) == length(plans),
            all(nzchar(names(plans))), !anyDuplicated(names(plans)),
            length(methods) > 0L, !anyDuplicated(methods))
  # Generate the full assignment once. Changing block boundaries or the
  # order of analysis conditions leaves each replicate unchanged.
  scores <- vapply(jobs$Seed, function(seed) {
    stats::simulate(pilot, seed = seed, ability = "population")[[1L]]
  }, numeric(nrow(roster)))
  weights <- c(R04 = 1, R02 = -1)
  truth <- sum(weights * stats::coef(pilot, type = "facets")[paste0("Rater:", names(weights))])
  stopifnot(is.finite(truth))
  summarize_fit <- function(f) {
    out <- data.frame(Converged = isTRUE(f$converged), Ready = isTRUE(f$readiness$ready),
                      Check = paste(f$readiness$reason_codes, collapse = ","),
                      Status = "not_converged", Error = NA_character_,
                      Estimate = NA_real_, SE = NA_real_, Lower = NA_real_, Upper = NA_real_)
    if (!is.null(f$error) && nzchar(f$error)) {
      out$Status <- "fit_error"
      out$Error <- f$error
    } else if (out$Converged) {
      tab <- mfrmr::mfrm_contrasts(f, list(gap = weights), facet = "Rater")$estimates
      cols <- c("Status", "Estimate", "SE", "Lower", "Upper")
      out[cols] <- tab[1L, cols]
    }
    out$Provided <- out$Status == "provided" && is.finite(out$Lower) && is.finite(out$Upper)
    out$Truth <- truth
    out$Width <- if (out$Provided) out$Upper - out$Lower else NA_real_
    out$Covered <- if (out$Provided) out$Lower <= truth && truth <= out$Upper else NA
    out
  }
  pieces <- list()
  for (plan in names(plans)) {
    keep <- roster$Rater %in% plans[[plan]]
    stopifnot(all(names(weights) %in% plans[[plan]]), all(plans[[plan]] %in% roster$Rater))
    for (method in methods) {
      values <- mfrmr::mfrm_batch_fit(
        roster[keep, ], "Person", c("Rater", "Criterion"), "Score",
        score_matrix = scores[keep, , drop = FALSE], method = method, model = "RSM",
        rating_min = pilot$rating_min, rating_max = pilot$rating_max, threads = threads,
        replicate_id = jobs$Replicate, FUN = summarize_fit, on_error = "record")
      status <- attr(values, "status")
      stopifnot(identical(status$ReplicateID, as.character(jobs$Replicate)))
      for (i in which(!is.na(status$CallbackError))) {
        values[[i]] <- summarize_fit(list(error = status$CallbackError[i]))
        values[[i]]$Status <- "callback_error"
        values[[i]]$Converged <- status$Converged[i]
        values[[i]]$Ready <- status$InferenceReady[i]
      }
      results <- do.call(rbind, values)
      pieces[[length(pieces) + 1L]] <- data.frame(
        Plan = plan, Method = method, jobs, Ratings = sum(keep), results, row.names = NULL)
      rm(values)
    }
  }
  do.call(rbind, pieces)
}
